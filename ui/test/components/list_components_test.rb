require "test_helper"

# A list on RubyUI's DataTable: its typed filters as a GET form, the search box, sortable
# column headers and pages
module ListComponentsTestHelpers
  LIST_CLASS = Class.new(Partitia::Ui::List) do
    text :q, columns: %i[title], label: "Search", placeholder: "Title"
    select :status, choices: -> { [ %w[open Open], %w[done Done] ] }, blank: "Open and done"
    owner :owner, label: "Owner"
    date_range :due, column: :due_on, label: "Due"
    sort :title, :title
    sort :created, :created_at
    default_sort "-created"
  end

  def list_class = LIST_CLASS

  def list(**params) = list_class.new(ListRecords::Item.all, params, user: Object.new)

  def render_component(component, path: "/items", &block)
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("PATH_INFO" => path, "HTTP_HOST" => "example.com")
    Nokogiri::HTML(controller.view_context.render(component, &block))
  end
end

class Partitia::Ui::ListFiltersTest < ActiveSupport::TestCase
  include ListComponentsTestHelpers

  setup { ListRecords.schema! }

  def filters_form
    render_component(Partitia::Ui::ListFilters.new(list: list(q: "plan", status: "done", owner: "mine", due_from: "2026-01-01", sort: "title"),
                                                   frame_id: "items_list", except: :q)).at("form[data-list=filters]")
  end

  test "draws the typed filters as a GET form applied on change, with the rest of the state kept" do
    form = filters_form

    expected = { "method" => "get", "action" => "/items", "data-turbo-frame" => "items_list",
                 "data-controller" => "partitia-ui--list-filters",
                 "data-action" => "change->partitia-ui--list-filters#submit formdata->partitia-ui--list-filters#compact" }

    assert_equal expected, form.to_h.slice(*expected.keys)
    assert_nil form.at("input[type=search]") # drawn elsewhere
    assert_equal({ "q" => "plan", "sort" => "title", "direction" => "asc" }, form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] })
    assert_equal "Apply", form.at("button[type=submit][data-partitia-ui--list-filters-target=apply]").text # hidden by the controller
    assert_equal "/items?direction=asc&sort=title", form.at("a[data-list=clear]")["href"]
    assert_nil form.at("script")
  end

  test "draws the typed filters with their current values" do
    form = filters_form

    assert_equal [ "Open and done", "Open", "Done" ], form.css("select[name=status] option").map(&:text)
    assert_equal "Done", form.at("select[name=status] option[selected]").text
    assert_equal "Mine", form.at("select[name=owner] option[selected]").text
    assert_equal "2026-01-01", form.at("input[name=due_from]")["value"]
    assert_equal "date", form.at("input[name=due_to]")["type"]
  end

  test "draws a text filter itself when not told otherwise, and no Clear link while nothing is filtered" do
    page = render_component(Partitia::Ui::ListFilters.new(list: list))

    assert_equal "Search", page.at("label[for=list_q]").text
    assert_equal({ "placeholder" => "Title", "type" => "search" }, page.at("input[name=q]").to_h.slice("placeholder", "type"))
    assert_nil page.at("form")["data-turbo-frame"]
    assert_nil page.at("a[data-list=clear]")
    assert_nil page.at("input[type=hidden]")
  end
end

class Partitia::Ui::ListTableTest < ActiveSupport::TestCase
  include ListComponentsTestHelpers

  PAGED = Class.new(LIST_CLASS) { per_page 2 }

  setup do
    ListRecords.schema!
    %w[A B C].each_with_index { |title, i| ListRecords::Item.create!(title: title, created_at: i.days.ago) }
  end

  def list_class = PAGED

  def table(list)
    render_component(Partitia::Ui::ListTable.new(list: list, id: "items", note: "3 things")) do |t|
      t.sort_head(:title, "Title")
      t.sort_head(:created, "Created", class: "text-right")
      t.sort_head(:owner, "Owner")
    end
  end

  test "is RubyUI's DataTable: a frame that advances the URL, the debounced search, the filters, the table" do
    page = table(list(q: "a", status: "open"))

    frame = page.at("turbo-frame#items_list")

    assert_equal({ "target" => "_top", "data-turbo-action" => "advance" }, frame.to_h.slice("target", "data-turbo-action"))
    assert frame.at("div[data-controller='ruby-ui--data-table']")

    search = frame.at("form[data-controller='ruby-ui--data-table-search']")
    expected = { "action" => "/items", "data-turbo-frame" => "items_list", "role" => "search", "aria-label" => "Search" }

    assert_equal expected, search.to_h.slice(*expected.keys)
    assert_equal({ "name" => "q", "value" => "a", "placeholder" => "Title" },
                 search.at("input[type=search]").to_h.slice("name", "value", "placeholder"))
    assert_equal({ "status" => "open" }, search.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] })

    assert_equal "a", frame.at("form[data-list=filters] input[name=q][type=hidden]")["value"]
    assert frame.at("table#items")
  end

  test "sorts through DataTableSortHead (sort and direction, filters kept, page dropped) and marks the sorted column" do
    page = table(list(status: "open", page: "2"))

    title = page.at("th[data-sort=title]")

    assert_equal "/items?status=open&sort=title&direction=asc", title.at("a")["href"]
    assert_nil title["aria-sort"]
    assert_equal "descending", page.at("th[data-sort=created]")["aria-sort"] # the default
    assert_includes page.at("th[data-sort=created]")["class"], "text-foreground"
    assert_includes page.at("th[data-sort=created]")["class"], "text-right"

    sorted = table(list(sort: "title", direction: "asc")).at("th[data-sort=title]")

    assert_equal "ascending", sorted["aria-sort"]
    assert_equal "/items?sort=title&direction=desc", sorted.at("a")["href"]
    assert_equal "/items", table(list(sort: "title", direction: "desc")).at("th[data-sort=title] a")["href"] # then the default

    owner = page.css("th").find { it.text == "Owner" }

    assert_nil owner.at("a")
  end

  test "pages with pagy: how many, the note, and links keeping the state" do
    page = table(list(sort: "title", page: "2"))

    assert_equal "3–3 of 3 · 3 things", page.at("[data-list=count]").text
    links = page.css("nav[role=navigation] a").to_h { [ it.text, it["href"] ] }

    assert_equal({ "1" => "/items?sort=title&direction=asc&page=1", "Previous" => "/items?sort=title&direction=asc&page=1" },
                 links.slice("1", "Previous"))
    assert_equal "2", page.at("nav[role=navigation] a[aria-current=page]").text
  end
end
