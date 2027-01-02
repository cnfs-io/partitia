# A space's items (dsm item list), as anfs's Items list: the filters on the left (state, kind, unit,
# waiting on; a search box), the table sortable by its columns, 50 a page. Open items (draft,
# ready) unless the state filter says otherwise; ?needs[]=person is "Waiting on you". On a phone
# the filters fold above the list and the table keeps id, title and state.
class Views::Items::Index < Views::Page
  def initialize(place:, list:, missing: nil)
    @place = place
    @list = list
    @missing = missing
  end

  def page_title = waiting? ? "Waiting on you" : "Items"

  def view_template
    header(page_title, place: @place, crumbs: [ [ page_title, nil ] ],
           description: waiting? ? "Open items whose next step is the person's." : "The items of #{@place.space}'s docs store.") do
      span(class: "text-sm tabular-nums text-muted-foreground", data: { count: true }) { "#{@list.total} of #{@list.all.size} items" } unless @missing
    end
    return render(Components::StoreMissing.new(space: @place.space, error: @missing)) if @missing

    div(class: "grid gap-6 lg:grid-cols-[15rem_minmax(0,1fr)]") do
      aside(aria_label: "Filters") { render Components::FilterSidebar.new(list: @list, action: @place.path("items"), placeholder: "Search id or title…") }
      section(class: "min-w-0") { @list.total.zero? ? none : table }
    end
  end

  private

  def waiting? = @list.selected(:needs) == [ "person" ]

  def table
    div(class: "overflow-hidden rounded-xl border border-border bg-card") do
      Table(class: "text-sm") do
        TableHeader(class: "bg-muted/40") do
          TableRow do
            sort_head(:id, "ID", "hidden whitespace-nowrap sm:table-cell")
            sort_head(:title, "Title", "w-full")
            sort_head(:state, "State", "whitespace-nowrap")
            sort_head(:kind, "Kind", "hidden lg:table-cell")
            sort_head(:priority, "Priority", "hidden md:table-cell")
            sort_head(:unit, "Unit", "hidden 2xl:table-cell")
            sort_head(:created, "Created", "hidden whitespace-nowrap xl:table-cell")
          end
        end
        TableBody do
          @list.records.each { row(it) }
        end
      end
      render Components::Pager.new(list: @list, action: @place.path("items"), noun: "items")
    end
  end

  def sort_head(key, label, classes = nil) = render(Components::SortHead.new(list: @list, key:, label:, action: @place.path("items"), class: classes))

  def row(item)
    href = @place.path("items", item.id)
    TableRow(class: "group relative", data: { item: item.id }) do
      TableCell(class: "hidden whitespace-nowrap font-mono text-xs text-muted-foreground sm:table-cell") { [ item.id, item.name ].compact.join(" ") }
      TableCell(class: "w-full max-w-0") do
        a(href:, class: "block truncate font-medium after:absolute after:inset-0 group-hover:underline", title: item.title) { item.title }
        div(class: "mt-0.5 flex items-center gap-2 text-xs sm:hidden") do
          span(class: "font-mono text-muted-foreground") { item.id }
          span(class: "inline-flex items-center gap-1 font-medium text-warning") { icon("inbox", class: "size-3"); plain "you" } if item.needs == "person"
        end
      end
      TableCell(class: "whitespace-nowrap") do
        status(:item, item.state, blocked: item.blocked, progress: item.progress)
        if item.needs == "person"
          span(class: "ml-2 hidden items-center gap-1 text-xs font-medium text-warning sm:inline-flex", title: item.needs_line.to_s) do
            icon("inbox", class: "size-3")
            plain "you"
          end
        end
      end
      TableCell(class: "hidden text-muted-foreground lg:table-cell") { item.kind }
      TableCell(class: "hidden md:table-cell") { render Components::Priority.new(item.priority) }
      TableCell(class: "hidden whitespace-nowrap text-muted-foreground 2xl:table-cell") { item.unit_id || muted }
      TableCell(class: "hidden text-muted-foreground xl:table-cell") { ago(item.created_at) }
    end
  end

  def none
    if @list.all.empty?
      render Components::EmptyState.new(title: "No items yet", description: "#{@place.space}'s docs store has no items. dsm item create writes one.", icon: "items")
    else
      render Components::EmptyState.new(title: "No items match", description: "Nothing among #{@list.all.size} items matches these filters.", icon: "search") do
        Link(href: @place.path("items"), variant: :outline, size: :sm) { "Reset filters" }
      end
    end
  end
end
