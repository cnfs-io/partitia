require "test_helper"

class Partitia::Anfs::SpaceTest < ActiveSupport::TestCase
  Space = Partitia::Anfs::Space

  ROWS = [
    { "space" => "anfs", "id" => "tkj76y3nfx", "status" => "ok", "dir" => "/home/u/spaces/anfs",
      "missing" => "0", "wrong" => "0", "in_the_way" => "0", "leftover" => "0", "coordinator" => "ok" },
    { "space" => "rws", "status" => "not installed" }
  ].freeze

  SHOW = { "space" => "anfs", "id" => "tkj76y3nfx", "status" => "ok", "dir" => "/home/u/spaces/anfs",
           "repos" => [ { "name" => "docs", "status" => "ok" } ], "skills" => [], "space_yml" => "name: anfs\n",
           "a_field_the_engine_does_not_know" => 1 }.freeze

  test "all: wsm.space.list's rows as spaces, wsm's space their name" do
    fake = stub_anfs("wsm.space.list" => ROWS)
    spaces = Space.all

    assert_equal %w[anfs rws], spaces.map(&:name)
    assert_equal "tkj76y3nfx", spaces.first.id
    assert_equal 0, spaces.first.missing
    assert_predicate spaces.first, :installed?
    refute_predicate spaces.last, :installed?
    assert_equal [ "wsm.space.list" ], fake.asked.map(&:method)
  end

  test "all passes its filters on" do
    fake = stub_anfs([ "wsm.space.list", { "status" => "ok" } ] => ROWS.first(1))

    assert_equal %w[anfs], Space.all(status: "ok").map(&:name)
    assert_equal({ "status" => "ok" }, fake.asked.first.params)
  end

  test "find: wsm.space.show, its repos and space.yml; a field it does not know is left out" do
    stub_anfs([ "wsm.space.show", { "space" => "anfs" } ] => SHOW)
    space = Space.find("anfs")

    assert_equal "anfs", space.name
    assert_equal "docs", space.repos.first[:name]
    assert_equal "name: anfs\n", space.space_yml
    assert_equal "anfs", space.to_param
    assert_equal [ "anfs" ], space.to_key
  end

  test "find of a space anfs does not know: NotFound" do
    stub_anfs([ "wsm.space.show", { "space" => "nope" } ] => Fake.failed("wsm: nothing defined under nope", exit: 1),
              "wsm.space.list" => ROWS)

    assert_raises(Partitia::Anfs::NotFound) { Space.find("nope") }
    assert_nil Space.find_by(name: "nope")
  end

  test "find of a space that is there but fails: the CallFailed" do
    stub_anfs([ "wsm.space.show", { "space" => "anfs" } ] => Fake.failed("wsm: broken", exit: 1), "wsm.space.list" => ROWS)

    error = assert_raises(Partitia::Anfs::CallFailed) { Space.find("anfs") }
    refute_kind_of Partitia::Anfs::NotFound, error
  end

  test "its docs store's records, through the space's name" do
    fake = stub_anfs do |method, params, _|
      { "wim.item.list" => [], "dsm.doc.list" => [], "dsm.record.question.list" => [] }.fetch(method) if params["space"] == "anfs"
    end
    space = Space.new(name: "anfs")

    assert_empty space.items(state: "draft")
    assert_empty space.documents
    assert_empty space.reports
    assert_empty space.questions
    assert_equal [ { "space" => "anfs", "state" => "draft" }, { "space" => "anfs" },
                   { "space" => "anfs", "type" => "report" }, { "space" => "anfs" } ], fake.asked.map(&:params)
  end

  test "create: wsm.space.create from the defaults, committed, under the write grant" do
    fake = stub_anfs(grant: "write") do |method, params, _|
      case method
      when "wsm.space.create" then [ { "space" => params["space"] } ]
      when "wsm.space.show" then SHOW.merge("space" => params["space"])
      end
    end
    events = []
    subscriber = Object.new.tap { |s| s.define_singleton_method(:emit) { |event| events << event } }
    Rails.event.subscribe(subscriber)

    space = Space.create("acme/marketing", answers: { "stores" => { "store" => "own" } })

    assert_equal "acme/marketing", space.name
    asked = fake.asked.first

    assert_equal "wsm.space.create", asked.method
    assert_equal({ "space" => "acme/marketing", "answers" => '{"stores":{"store":"own"}}', "commit" => true, "yes" => true }, asked.params)
    assert_equal "anfs.space.created", events.last[:name]
  ensure
    Rails.event.unsubscribe(subscriber) if subscriber
  end

  test "create under the read grant: Refused, nothing asked" do
    fake = stub_anfs

    assert_raises(Partitia::Anfs::Refused) { Space.create("acme/marketing") }
    assert_empty fake.asked
  end

  test "each verb is a span: partitia_anfs.space.<verb>, with the method" do
    stub_anfs("wsm.space.list" => ROWS)
    payloads = payloads_for("partitia_anfs.space.list") { Space.all }

    assert_equal [ "wsm.space.list" ], payloads.map { it[:method] }
  end

  test "as JSON, ActiveModel's" do
    stub_anfs("wsm.space.list" => ROWS.first(1))

    assert_equal "anfs", Space.all.first.as_json["name"]
  end
end
