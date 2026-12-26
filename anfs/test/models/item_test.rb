require "test_helper"

class Partitia::Anfs::ItemTest < ActiveSupport::TestCase
  Item = Partitia::Anfs::Item

  ROW = { "id" => "anfs-g61vs", "title" => "Partitia's engine on anfs", "kind" => "idea", "state" => "draft",
          "unit" => "toolkit-api", "priority" => 2, "created" => "2026-12-21", "blocked" => false,
          "tags" => [ "cnfs" ], "after" => [], "url" => "https://ui/anfs/items/anfs-g61vs",
          "alias" => "cowbell", "aliases" => [ "cowbell", "engine" ] }.freeze

  test "where: wim.item.list in the space, its filters, typed attributes" do
    fake = stub_anfs([ "wim.item.list", { "space" => "anfs", "state" => "draft" } ] => [ ROW ])
    item = Item.where(space: "anfs", state: "draft").sole

    assert_equal "anfs-g61vs", item.id
    assert_equal "anfs", item.space
    assert_equal Date.new(2026, 12, 21), item.created
    assert_equal 2, item.priority
    assert_equal [ "cnfs" ], item.tags
    assert_equal "cowbell", item.alias
    assert_equal %w[cowbell engine], item.aliases
    assert_predicate item, :draft?
    refute_predicate item, :done?
    assert_equal [ "wim.item.list" ], fake.asked.map(&:method)
  end

  test "where with limit and offset: dsm pages it, a Page of items with dsm's total (nothing sliced here)" do
    page = { "rows" => [ ROW ], "total" => 120, "offset" => 50, "next_cursor" => "abc" }
    fake = stub_anfs([ "wim.item.list", { "space" => "anfs", "state" => "ready", "limit" => 50, "offset" => 50 } ] => page)
    result = Item.where(space: "anfs", state: "ready", limit: 50, offset: 50)

    assert_instance_of Partitia::Anfs::SDK::Page, result
    assert_instance_of Item, result.first
    assert_equal [ "anfs-g61vs", 120, 50, "abc" ], [ result.first.id, result.total, result.offset, result.next_cursor ]
    assert_equal "anfs", result.first.space
    assert_equal [ { "space" => "anfs", "state" => "ready", "limit" => 50, "offset" => 50 } ], fake.asked.map(&:params)
  end

  test "where with no space: the config's" do
    stub_anfs([ "wim.item.list", { "space" => "acme" } ] => [], space: "acme")

    assert_empty Item.all
  end

  test "find: wim.item.show, its body and sections" do
    stub_anfs([ "wim.item.show", { "space" => "anfs", "ref" => "anfs-g61vs" } ] =>
                ROW.merge("body" => "# x\n", "sections" => { "plan" => "..." }, "type" => "item"))
    item = Item.find("anfs-g61vs", space: "anfs")

    assert_equal "# x\n", item.body
    assert_equal({ "plan" => "..." }, item.sections)
    assert_equal "anfs-g61vs", item.to_param
  end

  test "find of an item not there: NotFound" do
    stub_anfs([ "wim.item.show", { "space" => "anfs", "ref" => "anfs-zzzzz" } ] =>
                Fake.failed("dsm: anfs-zzzzz: no item, unit or document has that id", exit: 1),
              [ "wim.item.list", { "space" => "anfs", "id" => "anfs-zzzzz" } ] => [])

    assert_raises(Partitia::Anfs::NotFound) { Item.find("anfs-zzzzz", space: "anfs") }
    assert_nil Item.find_by(id: "anfs-zzzzz", space: "anfs")
  end

  test "find of a document's ref: NotFound, it is not an item" do
    stub_anfs([ "wim.item.show", { "space" => "anfs", "ref" => "adr/0001.md" } ] => { "type" => "adr", "title" => "x" })

    assert_raises(Partitia::Anfs::NotFound) { Item.find("adr/0001.md", space: "anfs") }
  end

  test "create: wim.item.create under the write grant, then read" do
    fake = stub_anfs(grant: "write") do |method, params, _|
      case method
      when "wim.item.create" then [ { "id" => "anfs-new01", "path" => "items/anfs-new01-a-task.md" } ]
      when "wim.item.show" then ROW.merge("id" => params["ref"], "title" => "A task", "kind" => "task")
      end
    end
    item = Item.create(space: "anfs", title: "A task", kind: "task", after: %w[anfs-a anfs-b])

    assert_equal "anfs-new01", item.id
    assert_equal({ "space" => "anfs", "title" => "A task", "kind" => "task", "after" => "anfs-a,anfs-b" }, fake.asked.first.params)
  end

  test "create's id from the path when the messages have only that" do
    stub_anfs(grant: "write") do |method, params, _|
      case method
      when "wim.item.create" then "items/anfs-new02-a-task.md\n"
      when "wim.item.show" then ROW.merge("id" => params["ref"])
      end
    end

    assert_equal "anfs-new02", Item.create(space: "anfs", title: "A task").id
  end

  test "create under the read grant: Refused, nothing asked" do
    fake = stub_anfs

    assert_raises(Partitia::Anfs::Refused) { Item.create(space: "anfs", title: "x") }
    assert_empty fake.asked
  end

  test "update_state: wim.item.update with a note, the state set" do
    fake = stub_anfs([ "wim.item.update", { "space" => "anfs", "id" => "anfs-g61vs", "assignment" => [ "state=done" ], "note" => "shipped" } ] =>
                       [ { "id" => "anfs-g61vs", "to" => "done" } ], grant: "write")
    item = Item.new(space: "anfs", id: "anfs-g61vs", state: "ready")

    assert_same item, item.update_state(:done, note: "shipped")
    assert_predicate item, :done?
    assert_equal [ "wim.item.update" ], fake.asked.map(&:method)
  end

  test "update_state refused by anfs (a done with unmerged commits): CallFailed, the state kept" do
    stub_anfs(grant: "write") { Fake.failed("dsm: done is refused: branch x not merged", exit: 1) }
    item = Item.new(space: "anfs", id: "anfs-g61vs", state: "ready")

    assert_raises(Partitia::Anfs::CallFailed) { item.update_state("done") }
    assert_predicate item, :ready?
  end

  test "its questions" do
    fake = stub_anfs([ "dsm.record.question.list", { "space" => "anfs", "id" => "anfs-g61vs" } ] => [])

    assert_empty Item.new(space: "anfs", id: "anfs-g61vs").questions
    assert_equal [ "dsm.record.question.list" ], fake.asked.map(&:method)
  end

  test "equal by space and id" do
    assert_equal Item.new(space: "a", id: "x", title: "one"), Item.new(space: "a", id: "x", title: "two")
    refute_equal Item.new(space: "a", id: "x"), Item.new(space: "b", id: "x")
  end
end
