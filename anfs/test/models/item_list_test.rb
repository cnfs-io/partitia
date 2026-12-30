require "test_helper"

class ItemListTest < ActiveSupport::TestCase
  Item = Struct.new(:id, :title, :state, :kind, :unit_id, :needs, :priority, :created_at, keyword_init: true)

  ITEMS = [
    Item.new(id: "a1", title: "B", state: "draft", kind: "plan", unit_id: "x", priority: 2, created_at: Date.new(2026, 1, 2)),
    Item.new(id: "a2", title: "A", state: "ready", kind: "bug", unit_id: "y", priority: 0, created_at: Date.new(2026, 1, 1)),
    Item.new(id: "a3", title: "C", state: "done", kind: "bug", unit_id: "x", created_at: Date.new(2026, 1, 3)),
    Item.new(id: "a4", title: "D", state: "draft", kind: "idea", needs: "person", created_at: Date.new(2026, 1, 4))
  ].freeze

  test "open by default; priority first, none last" do
    list = ItemList.new(ITEMS, {})

    assert_equal %w[a2 a1 a4], list.records.map(&:id)
  end

  test "a facet's counts are over what the other filters leave; states in their order" do
    list = ItemList.new(ITEMS, { "kind" => [ "bug" ] })

    assert_equal [ [ "draft", 0, true ], [ "ready", 1, true ], [ "done", 1, false ] ], list.facet(:state)
    assert_equal %w[a2], list.records.map(&:id)
  end

  test "an empty selection is every value" do
    assert_equal 4, ItemList.new(ITEMS, { "state" => [ "" ] }).total
  end

  test "only declared values, sorts and directions are read" do
    list = ItemList.new(ITEMS, { "state" => [ "nope", { "x" => 1 } ], "sort" => "drop table", "direction" => "sideways" })

    assert_equal [], list.selected(:state)
    assert_equal "priority", list.sort_key
    assert_equal "asc", list.direction
  end

  test "the search box: id or title" do
    assert_equal %w[a3], ItemList.new(ITEMS, { "q" => "c", "state" => [ "" ] }).records.map(&:id)
  end

  test "pages of 50, clamped" do
    many = (1..120).map { Item.new(id: "i#{it}", title: "t", state: "draft") }

    assert_equal 3, ItemList.new(many, {}).pages
    assert_equal 3, ItemList.new(many, { "page" => "99" }).page
    assert_equal 20, ItemList.new(many, { "page" => "3" }).records.size
    assert_equal 1, ItemList.new(many, { "page" => "x" }).page
  end

  test "pagy's series and range (anfs-gptfs Q18)" do
    many = (1..1000).map { Item.new(id: "i#{it}", title: "t", state: "draft") }
    list = ItemList.new(many, { "page" => "10" })

    assert_equal [ 1, :gap, 9, "10", 11, :gap, 20 ], list.series
    assert_equal [ 451, 500 ], [ list.pagy.from, list.pagy.to ]
    assert_equal [ 0, 0 ], ItemList.new([], {}).pagy.then { [ it.from, it.to ] }
  end
end
