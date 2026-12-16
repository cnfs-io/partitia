require "test_helper"

class Partitia::Ui::ListTest < ActiveSupport::TestCase
  LIST_CLASS = Class.new(Partitia::Ui::List) do
    text :q, columns: %i[title body]
    select :status, choices: -> { ListRecords::Item.statuses.keys.map { |s| [ s, s.humanize ] } + [ [ "all", "All" ] ] },
                    apply: ->(rel, value) { value == "all" ? rel : rel.where(status: value) },
                    otherwise: ->(rel) { rel.open }
    owner :owner
    date_range :due, column: :due_on
    date_range :created, column: :created_at
    sort :title, :title
    sort :due, :due_on
    sort :created, :created_at
    default_sort "-created"
  end

  setup do
    ListRecords.schema!
    @ada = ListRecords::Person.create!(name: "Ada")
    @bob = ListRecords::Person.create!(name: "Bob")
  end

  def item(title, **attrs) = ListRecords::Item.create!(title: title, **attrs)

  def list(**params) = LIST_CLASS.new(ListRecords::Item.all, params, user: @ada, owners: [ @ada, @bob ])

  def titles(**params) = list(**params).results.map(&:title)

  def sort_items
    item("B", due_on: Date.new(2026, 3, 1), created_at: 2.days.ago)
    item("A", due_on: nil, created_at: 1.day.ago)
    item("C", due_on: Date.new(2026, 1, 1), created_at: 3.days.ago)
  end

  def page(params)
    %w[A B C D E].each_with_index { |t, i| item(t, created_at: i.days.ago) } if ListRecords::Item.none?
    Class.new(LIST_CLASS) { per_page 2 }.new(ListRecords::Item.all, params, user: @ada)
  end

  test "text matches any of its columns, case-insensitively, with LIKE's wildcards taken literally" do
    item("Annual plan")
    item("Renewal", body: "the ANNUAL one")
    item("100% sure")
    item("Other")

    assert_equal [ "Annual plan", "Renewal" ].sort, titles(q: "annual").sort
    assert_equal [ "100% sure" ], titles(q: "%")
    assert_equal [ "Annual plan", "Renewal", "100% sure", "Other" ].sort, titles(q: "  ").sort
  end

  test "text calls a named scope when given one, and ignores non-String params" do
    klass = Class.new(Partitia::Ui::List) { text :q, scope: :titled }
    item("Plan")
    item("Other")

    assert_equal [ "Plan" ], klass.new(ListRecords::Item.all, { "q" => "pla" }).results.map(&:title)
    assert_equal 2, klass.new(ListRecords::Item.all, { "q" => [ "x" ] }).results.count
  end

  test "select applies `otherwise` with no choice, a valid choice when given, and ignores anything else" do
    item("Open one")
    item("Done one", status: :done)

    assert_equal [ "Open one" ], titles
    assert_equal [ "Done one" ], titles(status: "done")
    assert_equal [ "Done one", "Open one" ], titles(status: "all").sort
    assert_equal [ "Open one" ], titles(status: "1 OR 1=1")
    assert_nil list(status: "bogus").value(:status)
  end

  test "owner filters by mine, none, or one of the offered owners by GlobalID" do
    item("Ada's", owner: @ada)
    item("Bob's", owner: @bob)
    item("Nobody's")

    assert_equal [ "Ada's" ], titles(owner: "mine")
    assert_equal [ "Nobody's" ], titles(owner: "none")
    assert_equal [ "Bob's" ], titles(owner: @bob.to_gid.to_s)
  end

  test "owner offers mine only with a user, and never looks up an owner it does not offer" do
    carol = ListRecords::Person.create!(name: "Carol")
    item("Carol's", owner: carol)
    item("Ada's", owner: @ada)

    filter = list.filter(:owner)

    assert_equal %w[Mine Unassigned Ada Bob], filter.choices(list).map(&:last)
    assert_equal [ "none" ], filter.choices(LIST_CLASS.new(ListRecords::Item.all, {})).map(&:first)
    assert_equal [ "Ada's", "Carol's" ], titles(owner: carol.to_gid.to_s).sort # not offered: ignored
  end

  test "date_range includes both days, either end open, on date and datetime columns" do
    item("Early", due_on: Date.new(2026, 1, 1), created_at: Time.zone.local(2026, 1, 1, 23, 30))
    item("Mid", due_on: Date.new(2026, 1, 15), created_at: Time.zone.local(2026, 1, 15, 9))
    item("Late", due_on: Date.new(2026, 2, 1), created_at: Time.zone.local(2026, 2, 1, 0, 1))

    assert_equal %w[Early Mid], titles(due_from: "2026-01-01", due_to: "2026-01-15").sort
    assert_equal %w[Late Mid], titles(due_from: "2026-01-02").sort
    assert_equal [ "Early" ], titles(created_to: "2026-01-01")
    assert_equal %w[Late Mid], titles(created_from: "2026-02-01", created_to: "2026-01-15").sort # swapped
    assert_equal 3, titles(due_from: "not a date").size
  end

  test "sort orders by the default, a declared key either way (blanks last), and ignores an undeclared one" do
    sort_items

    assert_equal %w[A B C], titles
    assert_equal %w[A B C], titles(sort: "title")
    assert_equal %w[C B A], titles(sort: "title", direction: "desc")
    assert_equal %w[C B A], titles(sort: "due")
    assert_equal %w[B C A], titles(sort: "due", direction: "desc")
    assert_equal %w[A B C], titles(sort: "title", direction: "desc; DROP TABLE items") # asc
    assert_equal %w[A B C], titles(sort: "id; DROP TABLE items", direction: "asc") # the default
    assert_equal "created", list(sort: "nope").sort_key
    assert_equal :desc, list(sort: "nope").sort_direction
  end

  test "sort keeps the requested sort (never the default) in the query, and in the clear query" do
    sort_items

    assert_equal({ "q" => "x" }, list(q: "x").query)
    assert_equal({ "q" => "x", "sort" => "title", "direction" => "asc" }, list(q: "x", sort: "title").query)
    assert_equal "desc", list(sort: "title", direction: "desc").requested_direction
    assert_equal({}, list(direction: "desc").query)
    assert_equal({ "sort" => "due", "direction" => "desc" },
                 list(q: "x", status: "done", sort: "due", direction: "desc", page: "2").clear_query)
    assert_equal({ "status" => "done" }, list(q: "x", page: "2").query(q: nil, status: "done"))
  end

  test "pages serve the requested page of the results, past the last one the last, as a Pagy::Offset" do
    assert_equal %w[A B], page({}).records.map(&:title)
    assert_equal %w[C D], page({ "page" => "2" }).records.map(&:title)
    assert_equal %w[E], page({ "page" => "9" }).records.map(&:title)
    assert_equal 1, page({ "page" => "-1" }).pagy.page
    assert_equal 1, page({ "page" => "x" }).pagy.page

    pagy = page({ "page" => "2", "q" => "" }).pagy

    assert_equal [ 5, 3, 3, 4 ], [ pagy.count, pagy.pages, pagy.from, pagy.to ]
    assert_equal 25, Partitia::Ui::List.per_page_value
  end

  test "pages count the filtered results" do
    assert_equal 1, page({ "q" => "a" }).pagy.count
  end

  test "leaves out a filter or sort whose if: is false, params and all" do
    shown = false
    klass = Class.new(Partitia::Ui::List) do
      text :q, columns: %i[title], if: -> { shown }
      sort :title, :title, if: -> { shown }
    end
    item("A")

    hidden = klass.new(ListRecords::Item.all, { q: "zzz", sort: "title" })

    assert_empty hidden.filters
    assert_equal({}, hidden.query)
    assert_equal 1, hidden.results.count
  end

  test "says whether anything is filtered" do
    refute_predicate list, :filtered?
    refute_predicate list(sort: "title"), :filtered?
    assert_predicate list(owner: "mine"), :filtered?
  end
end
