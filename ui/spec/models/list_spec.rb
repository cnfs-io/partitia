require "rails_helper"

RSpec.describe Partitia::Ui::List do
  let(:list_class) do
    Class.new(described_class) do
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
  end

  let(:ada) { ListRecords::Person.create!(name: "Ada") }
  let(:bob) { ListRecords::Person.create!(name: "Bob") }

  before(:all) { ListRecords.schema! }
  before do
    ListRecords::Item.delete_all
    ListRecords::Person.delete_all
  end

  def item(title, **attrs) = ListRecords::Item.create!(title: title, **attrs)

  def list(**params) = list_class.new(ListRecords::Item.all, params, user: ada, owners: [ ada, bob ])

  def titles(**params) = list(**params).results.map(&:title)

  describe "text" do
    it "matches any of its columns, case-insensitively, with LIKE's wildcards taken literally" do
      item("Annual plan")
      item("Renewal", body: "the ANNUAL one")
      item("100% sure")
      item("Other")

      expect(titles(q: "annual")).to contain_exactly("Annual plan", "Renewal")
      expect(titles(q: "%")).to eq([ "100% sure" ])
      expect(titles(q: "  ")).to contain_exactly("Annual plan", "Renewal", "100% sure", "Other")
    end

    it "calls a named scope when given one, and ignores non-String params" do
      klass = Class.new(described_class) { text :q, scope: :titled }
      item("Plan")
      item("Other")

      expect(klass.new(ListRecords::Item.all, { "q" => "pla" }).results.map(&:title)).to eq([ "Plan" ])
      expect(klass.new(ListRecords::Item.all, { "q" => [ "x" ] }).results.count).to eq(2)
    end
  end

  describe "select" do
    it "applies `otherwise` with no choice, a valid choice when given, and ignores anything else" do
      item("Open one")
      item("Done one", status: :done)

      expect(titles).to eq([ "Open one" ])
      expect(titles(status: "done")).to eq([ "Done one" ])
      expect(titles(status: "all")).to contain_exactly("Open one", "Done one")
      expect(titles(status: "1 OR 1=1")).to eq([ "Open one" ])
      expect(list(status: "bogus").value(:status)).to be_nil
    end
  end

  describe "owner" do
    it "filters by mine, none, or one of the offered owners by GlobalID" do
      item("Ada's", owner: ada)
      item("Bob's", owner: bob)
      item("Nobody's")

      expect(titles(owner: "mine")).to eq([ "Ada's" ])
      expect(titles(owner: "none")).to eq([ "Nobody's" ])
      expect(titles(owner: bob.to_gid.to_s)).to eq([ "Bob's" ])
    end

    it "offers mine only with a user, and never looks up an owner it does not offer" do
      carol = ListRecords::Person.create!(name: "Carol")
      item("Carol's", owner: carol)
      item("Ada's", owner: ada)

      filter = list.filter(:owner)
      expect(filter.choices(list).map(&:last)).to eq(%w[Mine Unassigned Ada Bob])
      expect(filter.choices(list_class.new(ListRecords::Item.all, {})).map(&:first)).to eq([ "none" ])
      expect(titles(owner: carol.to_gid.to_s)).to contain_exactly("Carol's", "Ada's") # not offered: ignored
    end
  end

  describe "date_range" do
    it "includes both days, either end open, on date and datetime columns" do
      item("Early", due_on: Date.new(2026, 1, 1), created_at: Time.zone.local(2026, 1, 1, 23, 30))
      item("Mid", due_on: Date.new(2026, 1, 15), created_at: Time.zone.local(2026, 1, 15, 9))
      item("Late", due_on: Date.new(2026, 2, 1), created_at: Time.zone.local(2026, 2, 1, 0, 1))

      expect(titles(due_from: "2026-01-01", due_to: "2026-01-15")).to contain_exactly("Early", "Mid")
      expect(titles(due_from: "2026-01-02")).to contain_exactly("Mid", "Late")
      expect(titles(created_to: "2026-01-01")).to eq([ "Early" ])
      expect(titles(created_from: "2026-02-01", created_to: "2026-01-15")).to contain_exactly("Mid", "Late") # swapped
      expect(titles(due_from: "not a date").size).to eq(3)
    end
  end

  describe "sort" do
    before do
      item("B", due_on: Date.new(2026, 3, 1), created_at: 2.days.ago)
      item("A", due_on: nil, created_at: 1.day.ago)
      item("C", due_on: Date.new(2026, 1, 1), created_at: 3.days.ago)
    end

    it "orders by the default, a declared key either way (blanks last), and ignores an undeclared one" do
      expect(titles).to eq(%w[A B C])
      expect(titles(sort: "title")).to eq(%w[A B C])
      expect(titles(sort: "title", direction: "desc")).to eq(%w[C B A])
      expect(titles(sort: "due")).to eq(%w[C B A])
      expect(titles(sort: "due", direction: "desc")).to eq(%w[B C A])
      expect(titles(sort: "title", direction: "desc; DROP TABLE items")).to eq(%w[A B C]) # asc
      expect(titles(sort: "id; DROP TABLE items", direction: "asc")).to eq(%w[A B C]) # the default
      expect(list(sort: "nope").sort_key).to eq("created")
      expect(list(sort: "nope").sort_direction).to eq(:desc)
    end

    it "keeps the requested sort (never the default) in the query, and in the clear query" do
      expect(list(q: "x").query).to eq("q" => "x")
      expect(list(q: "x", sort: "title").query).to eq("q" => "x", "sort" => "title", "direction" => "asc")
      expect(list(sort: "title", direction: "desc").requested_direction).to eq("desc")
      expect(list(direction: "desc").query).to eq({})
      expect(list(q: "x", status: "done", sort: "due", direction: "desc", page: "2").clear_query).to eq("sort" => "due", "direction" => "desc")
      expect(list(q: "x", page: "2").query(q: nil, status: "done")).to eq("status" => "done")
    end
  end

  describe "pages" do
    let(:paged) { Class.new(list_class) { per_page 2 } }

    def page(params) = paged.new(ListRecords::Item.all, params, user: ada)

    before { %w[A B C D E].each_with_index { |t, i| item(t, created_at: i.days.ago) } }

    it "serves the requested page of the results, past the last one the last, as a Pagy::Offset" do
      expect(page({}).records.map(&:title)).to eq(%w[A B])
      expect(page({ "page" => "2" }).records.map(&:title)).to eq(%w[C D])
      expect(page({ "page" => "9" }).records.map(&:title)).to eq(%w[E])
      expect(page({ "page" => "-1" }).pagy.page).to eq(1)
      expect(page({ "page" => "x" }).pagy.page).to eq(1)

      pagy = page({ "page" => "2", "q" => "" }).pagy
      expect([ pagy.count, pagy.pages, pagy.from, pagy.to ]).to eq([ 5, 3, 3, 4 ])
      expect(described_class.per_page_value).to eq(25)
    end

    it "counts the filtered results" do
      expect(page({ "q" => "a" }).pagy.count).to eq(1)
    end
  end

  it "leaves out a filter or sort whose if: is false, params and all" do
    shown = false
    klass = Class.new(described_class) do
      text :q, columns: %i[title], if: -> { shown }
      sort :title, :title, if: -> { shown }
    end
    item("A")

    hidden = klass.new(ListRecords::Item.all, { q: "zzz", sort: "title" })
    expect(hidden.filters).to be_empty
    expect(hidden.query).to eq({})
    expect(hidden.results.count).to eq(1)
  end

  it "says whether anything is filtered" do
    expect(list).not_to be_filtered
    expect(list(sort: "title")).not_to be_filtered
    expect(list(owner: "mine")).to be_filtered
  end
end
