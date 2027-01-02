# A space's documents (dsm document) or its reports (kind report): filters by kind, unit and
# status, a search box, sortable columns. ?kind[]=adr is Decisions.
class Views::Documents::Index < Views::Page
  def initialize(place:, list:, kind:, missing: nil)
    @place = place
    @list = list
    @kind = kind
    @missing = missing
  end

  def page_title
    return "Reports" if @kind == :reports

    @list.selected(:kind) == [ "adr" ] ? "Decisions" : "Documents"
  end

  def view_template
    description = @kind == :reports ? "The reports in #{@place.space}'s docs store, written by its report routines." : "What #{@place.space}'s docs store holds that is not work: ADRs, guides, notes, research, reviews."
    header(page_title, place: @place, crumbs: [ [ page_title, nil ] ], description:) do
      span(class: "text-sm tabular-nums text-muted-foreground", data: { count: true }) { "#{@list.total} of #{@list.all.size}" } unless @missing
    end
    return render(Components::StoreMissing.new(space: @place.space, error: @missing)) if @missing

    div(class: "grid gap-6 lg:grid-cols-[15rem_minmax(0,1fr)]") do
      aside(aria_label: "Filters") { render Components::FilterSidebar.new(list: @list, action:, placeholder: "Search titles…") }
      section(class: "min-w-0") { @list.total.zero? ? none : table }
    end
  end

  private

  def action = @place.path(@kind.to_s)

  def table
    div(class: "overflow-hidden rounded-xl border border-border bg-card") do
      Table(class: "text-sm") do
        TableHeader(class: "bg-muted/40") do
          TableRow do
            sort_head(:title, "Title", "w-full")
            sort_head(:kind, "Kind", "hidden sm:table-cell")
            sort_head(:unit, "Unit", "hidden xl:table-cell")
            sort_head(:updated, "Updated", "whitespace-nowrap")
          end
        end
        TableBody { @list.records.each { row(it) } }
      end
      render Components::Pager.new(list: @list, action:, noun: @kind.to_s)
    end
  end

  def sort_head(key, label, classes = nil) = render(Components::SortHead.new(list: @list, key:, label:, action:, class: classes))

  def row(doc)
    TableRow(class: "group relative", data: { document: doc.path }) do
      TableCell(class: "w-full max-w-0") do
        a(href: @place.path(@kind.to_s, *doc.path.split("/")), class: "block truncate font-medium after:absolute after:inset-0 group-hover:underline",
          title: doc.title) { doc.title.presence || doc.path }
        p(class: "truncate text-xs text-muted-foreground") { doc.description.presence || doc.path }
      end
      TableCell(class: "hidden sm:table-cell") { Badge(variant: :outline, size: :sm) { doc.kind.to_s } }
      TableCell(class: "hidden whitespace-nowrap text-muted-foreground xl:table-cell") { doc.unit_id || muted }
      TableCell(class: "whitespace-nowrap text-muted-foreground") { ago(doc.day) }
    end
  end

  def none
    if @list.all.empty?
      render Components::EmptyState.new(title: "No #{@kind} yet", description: @kind == :reports ? "The report routines write reports here." : "dsm document create writes one.", icon: "docs")
    else
      render Components::EmptyState.new(title: "Nothing matches", description: "None of #{@list.all.size} matches these filters.", icon: "search") do
        Link(href: action, variant: :outline, size: :sm) { "Reset filters" }
      end
    end
  end
end
