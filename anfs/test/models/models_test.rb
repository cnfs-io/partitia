require "test_helper"

# anfs-model's models through the engine (anfs-sbfx0): the app's client, the grant before a write,
# a span per call, a Rails.event per write, their errors as HTTP statuses. The models themselves
# are anfs's (anfs-io/sdk's model/, its own tests).
class Partitia::Anfs::ModelsTest < ActiveSupport::TestCase
  SPACES = [ { "space" => "anfs" }, { "space" => "anfs/marketing" }, { "space" => "anfs/marketing/blog" } ].freeze
  ITEM = { "id" => "anfs-x", "state" => "draft", "title" => "Quote for acme" }.freeze

  test "the models call the engine's client: an organisation's spaces and a space's children" do
    fake = stub_anfs { |method, params, _| method == "wsm.space.list" ? SPACES.select { it["space"].start_with?(params["spec"].delete_suffix("/")) } : flunk }

    assert_equal %w[anfs anfs/marketing anfs/marketing/blog], Anfs::Space.where(organization: "anfs").map(&:space)
    assert_equal %w[anfs/marketing], Anfs::Space.from_row({ "space" => "anfs" }).children.map(&:space)
    assert_equal [ { "spec" => "anfs/" } ], fake.asked.map(&:params).uniq
  end

  test "each call is a span: partitia_anfs.<noun>.<verb>, with its method" do
    stub_anfs("dsm.item.list" => [ ITEM ])
    spans = payloads_for("partitia_anfs.item.list") { Anfs::Model::Dsm::Item.all.to_a }

    assert_equal [ { method: "dsm.item.list" } ], spans
  end

  test "a write under the read grant is refused before it leaves" do
    fake = stub_anfs { flunk "no request" }
    item = Anfs::Model::Dsm::Item.from_row(ITEM, space: "anfs")
    item.state = "done"

    assert_raises(Anfs::SDK::Refused) { item.save }
    assert_empty fake.asked
  end

  test "under the write grant a save is the command's, and its event is reported" do
    fake = stub_anfs(grant: "write") { |method, params, _| method == "dsm.item.update" ? [] : ITEM.merge("id" => params["ref"], "state" => "done") }
    item = Anfs::Model::Dsm::Item.from_row(ITEM, space: "anfs")
    item.state = "done"

    events = []
    subscriber = Class.new { define_method(:emit) { |event| events << event } }.new
    Rails.event.subscribe(subscriber)

    assert item.save
    Rails.event.unsubscribe(subscriber)

    assert_equal [ "dsm.item.update", "dsm.item.show" ], fake.asked.map(&:method)
    assert_equal "done", item.state
    event = events.find { it[:name] == "anfs.item.updated" }

    assert_equal "dsm.item.update", event[:payload][:method]
    assert_equal [ "state=done" ], event[:payload][:params]["assignment"]
  end

  test "a refusal is the model's errors, its field's when the command names one" do
    stub_anfs(grant: "write") { Fake.field_error("a state is one of: draft ready done dropped", field: "state", code: "invalid") }
    item = Anfs::Model::Dsm::Item.from_row(ITEM, space: "anfs")
    item.state = "bogus"

    refute item.save
    assert_equal [ "a state is one of: draft ready done dropped" ], item.errors[:state]
  end

  test "their errors answer HTTP statuses" do
    responses = Rails.application.config.action_dispatch.rescue_responses

    assert_equal :not_found, responses["Anfs::Model::RecordNotFound"]
    assert_equal :not_found, responses["Anfs::Model::StoreNotReachable"]
    assert_equal :not_found, responses["Anfs::SDK::NotFound"]
    assert_equal :not_found, responses["Anfs::SDK::NoStore"]
    assert_equal :forbidden, responses["Anfs::SDK::Refused"]
    assert_equal :conflict, responses["Anfs::Model::StaleObjectError"]
    assert_equal :service_unavailable, responses["Anfs::SDK::ConnectionError"]
    assert_equal :unprocessable_content, responses["Anfs::Model::RecordInvalid"]
  end

  test "a space that is not there is RecordNotFound" do
    stub_anfs { |method, _, _| method == "wsm.space.show" ? Fake.failed("wsm: nothing defined under nope", exit: 1) : [] }

    assert_raises(Anfs::Model::RecordNotFound) { Anfs::Space.find("nope") }
  end

  test "the SDK itself, for a noun no model has" do
    stub_anfs("dsm.document.list" => [ { "path" => "adr/0001-x.md", "kind" => "adr" } ])

    assert_equal "adr", Partitia::Anfs.client.dsm.document.list.first.kind
  end
end
