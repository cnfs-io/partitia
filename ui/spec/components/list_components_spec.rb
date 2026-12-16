require "rails_helper"

# A list on RubyUI's DataTable: its typed filters as a GET form, the search box, sortable
# column headers and pages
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

  def render_component(component, path: "/items", &block)
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("PATH_INFO" => path, "HTTP_HOST" => "example.com")
    Nokogiri::HTML(controller.view_context.render(component, &block))
  end

  describe Partitia::Ui::ListFilters do
    it "draws the typed filters as a GET form applied on change, with the current values and the rest of the state kept" do
      page = render_component(described_class.new(list: list(q: "plan", status: "done", owner: "mine", due_from: "2026-01-01", sort: "title"),
                                                  frame_id: "items_list", except: :q))

      form = page.at("form[data-list=filters]")
      expect(form.to_h).to include("method" => "get", "action" => "/items", "data-turbo-frame" => "items_list",
                                   "data-controller" => "partitia-ui--list-filters", "data-action" => "change->partitia-ui--list-filters#submit formdata->partitia-ui--list-filters#compact")
      expect(form.at("input[type=search]")).to be_nil # drawn elsewhere
      expect(form.css("select[name=status] option").map(&:text)).to eq([ "Open and done", "Open", "Done" ])
      expect(form.at("select[name=status] option[selected]").text).to eq("Done")
      expect(form.at("select[name=owner] option[selected]").text).to eq("Mine")
      expect(form.at("input[name=due_from]")["value"]).to eq("2026-01-01")
      expect(form.at("input[name=due_to]")["type"]).to eq("date")
      expect(form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }).to eq("q" => "plan", "sort" => "title", "direction" => "asc")
      expect(form.at("button[type=submit][data-partitia-ui--list-filters-target=apply]").text).to eq("Apply") # hidden by the controller
      expect(form.at("a[data-list=clear]")["href"]).to eq("/items?direction=asc&sort=title")
      expect(form.at("script")).to be_nil
    end

    it "draws a text filter itself when not told otherwise, and no Clear link while nothing is filtered" do
      page = render_component(described_class.new(list: list))

      expect(page.at("label[for=list_q]").text).to eq("Search")
      expect(page.at("input[name=q]").to_h).to include("placeholder" => "Title", "type" => "search")
      expect(page.at("form")["data-turbo-frame"]).to be_nil
      expect(page.at("a[data-list=clear]")).to be_nil
      expect(page.at("input[type=hidden]")).to be_nil
    end
  end

  describe Partitia::Ui::ListTable do
    let(:list_class) do
      Class.new(super()) { per_page 2 }
    end

    before do
      ListRecords::Item.delete_all
      %w[A B C].each_with_index { |title, i| ListRecords::Item.create!(title: title, created_at: i.days.ago) }
    end

    def table(list)
      render_component(described_class.new(list: list, id: "items", note: "3 things")) do |t|
        t.sort_head(:title, "Title")
        t.sort_head(:created, "Created", class: "text-right")
        t.sort_head(:owner, "Owner")
      end
    end

    it "is RubyUI's DataTable: a frame that advances the URL, the debounced search, the filters, the table" do
      page = table(list(q: "a", status: "open"))

      frame = page.at("turbo-frame#items_list")
      expect(frame.to_h).to include("target" => "_top", "data-turbo-action" => "advance")
      expect(frame.at("div[data-controller='ruby-ui--data-table']")).not_to be_nil

      search = frame.at("form[data-controller='ruby-ui--data-table-search']")
      expect(search.to_h).to include("action" => "/items", "data-turbo-frame" => "items_list", "role" => "search", "aria-label" => "Search")
      expect(search.at("input[type=search]").to_h).to include("name" => "q", "value" => "a", "placeholder" => "Title")
      expect(search.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }).to eq("status" => "open")

      expect(frame.at("form[data-list=filters] input[name=q][type=hidden]")["value"]).to eq("a")
      expect(frame.at("table#items")).not_to be_nil
    end

    it "sorts through DataTableSortHead (sort and direction, filters kept, page dropped) and marks the sorted column" do
      page = table(list(status: "open", page: "2"))

      title = page.at("th[data-sort=title]")
      expect(title.at("a")["href"]).to eq("/items?status=open&sort=title&direction=asc")
      expect(title["aria-sort"]).to be_nil
      expect(page.at("th[data-sort=created]")["aria-sort"]).to eq("descending") # the default
      expect(page.at("th[data-sort=created]")["class"]).to include("text-foreground", "text-right")

      sorted = table(list(sort: "title", direction: "asc")).at("th[data-sort=title]")
      expect(sorted["aria-sort"]).to eq("ascending")
      expect(sorted.at("a")["href"]).to eq("/items?sort=title&direction=desc")
      expect(table(list(sort: "title", direction: "desc")).at("th[data-sort=title] a")["href"]).to eq("/items") # then the default

      owner = page.css("th").find { it.text == "Owner" }
      expect(owner.at("a")).to be_nil
    end

    it "pages with pagy: how many, the note, and links keeping the state" do
      page = table(list(sort: "title", page: "2"))

      expect(page.at("[data-list=count]").text).to eq("3–3 of 3 · 3 things")
      links = page.css("nav[role=navigation] a").to_h { [ it.text, it["href"] ] }
      expect(links).to include("1" => "/items?sort=title&direction=asc&page=1", "Previous" => "/items?sort=title&direction=asc&page=1")
      expect(page.at("nav[role=navigation] a[aria-current=page]").text).to eq("2")
    end
  end
end
