require "rails_helper"

# A list's filters as a GET form, and its sortable column headers as links
RSpec.describe "Partitia::Ui list components" do
  let(:list_class) do
    Class.new(Partitia::Ui::List) do
      text :q, columns: %i[title], label: "Search", placeholder: "Title"
      select :status, choices: -> { [ %w[open Open], %w[done Done] ] }, blank: "Open and done"
      owner :owner, label: "Owner"
      date_range :due, column: :due_on, label: "Due"
      sort :title, :title
      sort :created, :created_at
      default_sort "-created"
    end
  end

  before(:all) { ListRecords.schema! }

  def list(**params) = list_class.new(ListRecords::Item.all, params, user: Object.new)

  def render_component(component, path: "/items")
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("PATH_INFO" => path, "HTTP_HOST" => "example.com")
    Nokogiri::HTML(controller.view_context.render(component))
  end

  describe Partitia::Ui::ListFilters do
    it "draws each filter as a GET form field, with the current values and the sort kept" do
      page = render_component(described_class.new(list: list(q: "plan", status: "done", owner: "mine", due_from: "2026-01-01", sort: "title")))

      form = page.at("form[data-list=filters]")
      expect(form["method"]).to eq("get")
      expect(form["action"]).to eq("/items")
      expect(form.at("label[for=list_q]").text).to eq("Search")
      expect(form.at("input[name=q]").to_h).to include("value" => "plan", "placeholder" => "Title", "type" => "search")
      expect(form.css("select[name=status] option").map(&:text)).to eq([ "Open and done", "Open", "Done" ])
      expect(form.at("select[name=status] option[selected]").text).to eq("Done")
      expect(form.at("select[name=owner] option[selected]").text).to eq("Mine")
      expect(form.at("input[name=due_from]")["value"]).to eq("2026-01-01")
      expect(form.at("input[name=due_to]")["type"]).to eq("date")
      expect(form.at("input[type=hidden][name=sort]")["value"]).to eq("title")
      expect(form.at("a[data-list=clear]")["href"]).to eq("/items?sort=title")
      expect(form.at("script")).to be_nil
    end

    it "has no Clear link while nothing is filtered" do
      page = render_component(described_class.new(list: list))

      expect(page.at("a[data-list=clear]")).to be_nil
      expect(page.at("input[name=sort]")).to be_nil
    end
  end

  describe Partitia::Ui::SortHeader do
    def header(list, key) = render_component(described_class.new(list: list, key: key, label: key.to_s.humanize)).at("th")

    it "links to the list sorted by its key, keeping the filters, and marks the sorted one" do
      title = header(list(q: "plan"), :title)
      expect(title.at("a")["href"]).to eq("/items?q=plan&sort=title")
      expect(title["aria-sort"]).to be_nil

      created = header(list(q: "plan"), :created)
      expect(created["aria-sort"]).to eq("descending")
      expect(created.at("a")["href"]).to eq("/items?q=plan&sort=created")

      expect(header(list(sort: "title"), :title)["aria-sort"]).to eq("ascending")
      expect(header(list(sort: "title"), :title).at("a")["href"]).to eq("/items?sort=-title")
    end

    it "is a plain header for a key the list does not sort by" do
      th = header(list, :owner)
      expect(th.text).to eq("Owner")
      expect(th.at("a")).to be_nil
    end
  end
end
