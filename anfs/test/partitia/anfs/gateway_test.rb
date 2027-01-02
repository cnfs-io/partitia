require "test_helper"

# The one way to anfs: what a write's event says of its params, and which grant a call needs
class Partitia::Anfs::GatewayTest < ActiveSupport::TestCase
  # The methods of a tool opened by its own package: rpc.discover has them, never the SDK's GRANTS
  DISCOVERED = [
    { "name" => "acme.quote.list", "x-anfs-grant" => "read" },
    { "name" => "acme.quote.logs", "x-anfs-grant" => "read", "x-anfs-write-if" => "follow" },
    { "name" => "acme.quote.create", "x-anfs-grant" => "write",
      "params" => [ { "name" => "title" }, { "name" => "auth", "x-anfs-sensitive" => true } ] },
    { "name" => "acme.quote.edit", "x-anfs-grant" => "terminal" },
    { "name" => "acme.quote.odd" }
  ].freeze

  test "a write's event masks what is sensitive, by the app's filter_parameters: a param, a nested value" do
    params = event_params({ "name" => "x", "password" => "hunter2", "options" => { "api_token" => "hunter2", "keep" => [ { "secret" => "hunter2" } ] } })

    assert_equal "x", params["name"]
    assert_equal "[FILTERED]", params["password"]
    assert_equal({ "api_token" => "[FILTERED]", "keep" => [ { "secret" => "[FILTERED]" } ] }, params["options"])
  end

  test "a write's event masks a sensitive setting among KEY=VALUE assignments" do
    params = event_params({ "assignment" => [ "state=done", "DB_PASSWORD=hunter2=\nhunter2", "note=a=b" ], "setting" => "api_token=hunter2" })

    assert_equal [ "state=done", "DB_PASSWORD=[FILTERED]", "note=a=b" ], params["assignment"]
    assert_equal "api_token=[FILTERED]", params["setting"]
  end

  test "a write's event masks what the app adds to the family's list" do
    ENV["PARTITIA_REDACTION_ADDITIONAL_FIELDS"] = "auth"
    Partitia::Support::RedactionConfig.reset_instance!

    assert_equal "[FILTERED]", event_params({ "auth" => "hunter2" })["auth"]
  ensure
    ENV.delete("PARTITIA_REDACTION_ADDITIONAL_FIELDS")
    Partitia::Support::RedactionConfig.reset_instance!
  end

  test "anfs is sent the params as they are, and the span has none" do
    fake = stub_anfs(grant: "write") { [] }
    given = { "assignment" => [ "password=hunter2" ], "token" => "hunter2" }
    spans = payloads_for("partitia_anfs.config.update") { gateway.call("pcm.config.update", given) }

    assert_equal given, fake.asked.sole.params
    assert_equal [ { method: "pcm.config.update" } ], spans
  end

  test "a write's event masks the params anfs's schema marks sensitive, for a tool the SDK does not know" do
    fake = stub_discovered(grant: "write")
    given = { title: "x", auth: "hunter2" }
    reported = events { 2.times { gateway.call("acme.quote.create", given) } }

    assert_equal [ { "title" => "x", "auth" => "[FILTERED]" } ] * 2, reported.map { it[:payload][:params] }
    assert_equal({ "title" => "x", "auth" => "hunter2" }, fake.asked.last.params)
    assert_equal %w[rpc.discover acme.quote.create acme.quote.create], fake.asked.map(&:method)
  end

  test "a write's event masks the params the SDK's table marks, with no lookup" do
    fake = stub_anfs(grant: "write") { [] }
    event = events { gateway.call("anfs.subscription.create", { auth: "hunter2", label: "Safari" }) }.sole

    assert_equal({ "auth" => "[FILTERED]", "label" => "Safari" }, event[:payload][:params])
    assert_equal %w[anfs.subscription.create], fake.asked.map(&:method)
  end

  test "another tool's read is a read, by rpc.discover's grant: its own method asked for, once" do
    fake = stub_discovered({ "acme.quote.list" => [ { "id" => "q1" } ] })

    2.times { assert_equal [ { "id" => "q1" } ], gateway.call("acme.quote.list") }
    assert_equal %w[rpc.discover acme.quote.list acme.quote.list], fake.asked.map(&:method)
    assert_equal({ "method" => "acme.quote.list" }, fake.asked.first.params)
  end

  test "another tool's read reports no event under the write grant" do
    stub_discovered(grant: "write")

    assert_empty events { gateway.call("acme.quote.list") }
  end

  test "a method the SDK knows asks for no grant" do
    fake = stub_anfs(grant: "write") { [] }
    gateway.call("dsm.item.list")
    gateway.call("pcm.config.update")

    assert_equal %w[dsm.item.list pcm.config.update], fake.asked.map(&:method)
  end

  test "another tool's write, terminal, undeclared grant and unknown method are writes" do
    fake = stub_discovered

    %w[acme.quote.create acme.quote.edit acme.quote.odd acme.quote.nope].each do |method|
      assert_raises(Anfs::SDK::Refused, method) { gateway.call(method) }
    end
    assert_equal %w[rpc.discover], fake.asked.map(&:method).uniq
  end

  test "a read given the param that makes it a write is a write: another tool's, and one the SDK knows" do
    stub_discovered({ "acme.quote.logs" => "a line", "pcm.container.logs" => "a line" })

    %w[acme.quote.logs pcm.container.logs].each do |method|
      assert_equal "a line", gateway.call(method, { "tail" => 5 })
      assert_raises(Anfs::SDK::Refused, method) { gateway.call(method, { follow: true }) }
    end
  end

  test "a failed lookup stays a write, and is asked again only after a while, each method on its own" do
    down = true
    fake = stub_anfs { |method, params, _| method == "rpc.discover" ? (down ? Fake.unreachable("down") : discovered(params)) : [] }

    2.times { assert_raises(Anfs::SDK::Refused) { gateway.call("acme.quote.list") } }
    assert_equal %w[rpc.discover], fake.asked.map(&:method)

    down = false

    assert_empty gateway.call("acme.quote.logs")
    assert_raises(Anfs::SDK::Refused) { gateway.call("acme.quote.list") }
    later { assert_empty gateway.call("acme.quote.list") }

    down = true

    later(2) { assert_empty gateway.call("acme.quote.list") }
  end

  test "an answer that does not name the method stays a write" do
    [ nil, "text", {}, { "methods" => [ "x", {} ] }, { "methods" => [ { "name" => "acme.quote.logs", "x-anfs-grant" => "read" } ] } ].each do |answer|
      stub_anfs { answer }

      assert_raises(Anfs::SDK::Refused) { gateway.call("acme.quote.list") }
    end
  end

  test "threads that need the same method share one lookup" do
    fake = stub_anfs do |method, params, _|
      next [] unless method == "rpc.discover"

      sleep 0.05
      discovered(params)
    end
    Array.new(5) { Thread.new { gateway.call("acme.quote.list") } }.each(&:join)

    assert_equal 1, fake.asked.count { it.method == "rpc.discover" }
  end

  test "reset! forgets the grants" do
    stub_discovered
    gateway.call("acme.quote.list")
    stub_anfs { { "methods" => [] } }

    assert_raises(Anfs::SDK::Refused) { gateway.call("acme.quote.list") }
  end

  test "call_raw, which anfs-model's gateway reads and writes through, is held to the grant, a span and an event as call is" do
    model = Anfs::Model::Gateway.new(gateway)
    stub_anfs("dsm.store.list" => [ { "id" => "s1" } ])

    assert_equal [ { "id" => "s1" } ], model.stores
    assert_raises(Anfs::SDK::Refused) { gateway.call_raw("pcm.config.update", { "setting" => "a=b" }) }

    stub_anfs(grant: "write") { [] }
    given = { "assignment" => [ "password=hunter2" ], "yes" => true }
    spans = nil
    event = events { spans = payloads_for("partitia_anfs.config.update") { gateway.call_raw("pcm.config.update", given) } }.sole

    assert_equal [ { method: "pcm.config.update" } ], spans
    assert_equal({ "assignment" => [ "password=[FILTERED]" ] }, event[:payload][:params])
  end

  private

  def gateway = Partitia::Anfs.gateway

  # rpc.discover's answer given its method: only the one it names
  def discovered(params) = { "methods" => DISCOVERED.select { it["name"] == params.fetch("method") } }

  # An anfs with the other tool: results by method, else an empty list
  def stub_discovered(results = {}, grant: "read")
    stub_anfs(grant:) { |method, params, _| method == "rpc.discover" ? discovered(params) : results.fetch(method, []) }
  end

  # Past the wait between two lookups, n times over
  def later(times = 1, &)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC) + (times * (Partitia::Anfs::Grants::RETRY + 1))
    Process.stub(:clock_gettime, now, &)
  end

  # What Rails.event reported in the block
  def events
    seen = []
    subscriber = Class.new { define_method(:emit) { |event| seen << event } }.new
    Rails.event.subscribe(subscriber)
    yield
    seen
  ensure
    Rails.event.unsubscribe(subscriber)
  end

  # The params in the event of a write given these
  def event_params(params)
    stub_anfs(grant: "write") { [] }
    events { gateway.call("pcm.config.update", params.merge("yes" => true)) }.sole[:payload][:params].tap { refute_includes it, "yes" }
  end
end
