# Spaces: a space's sub-spaces (/anfs/spaces), or every space wsm knows (/admin/spaces), with each
# one's state, where it is and its coordinator's
class Views::Spaces::Index < Views::Page
  def initialize(place:, spaces:, title:, scope:)
    @place = place
    @spaces = spaces
    @title = title
    @scope = scope
  end

  def page_title = @title

  def view_template
    description = @scope ? "The spaces under #{@scope}." : "Every space wsm knows on this machine, by organisation."
    header(@title, place: @place, crumbs: (@place ? [ [ "Spaces", nil ] ] : []), description:) do
      span(class: "text-sm tabular-nums text-muted-foreground") { "#{@spaces.size} #{@spaces.size == 1 ? 'space' : 'spaces'}" }
    end
    if @spaces.empty?
      render Components::EmptyState.new(title: "No spaces under #{@scope}", description: "wsm new #{@scope}/<name> makes one.", icon: "spaces")
      return
    end

    div(class: "overflow-hidden rounded-xl border border-border bg-card") do
      Table(class: "text-sm") do
        TableHeader(class: "bg-muted/40") do
          TableRow do
            TableHead { "Space" }
            TableHead(class: "w-36") { "State" }
            TableHead(class: "hidden md:table-cell") { "Where" }
            TableHead(class: "hidden w-32 lg:table-cell") { "Coordinator" }
          end
        end
        TableBody do
          @spaces.each do |space|
            TableRow(class: "group relative", data: { space: space.space }) do
              TableCell do
                a(href: Place.for_space(space.space), class: "font-medium after:absolute after:inset-0 group-hover:underline") { space.space }
                p(class: "truncate font-mono text-xs text-muted-foreground md:hidden") { space.dir } if space.dir
              end
              TableCell { status(:space, space.status) }
              TableCell(class: "hidden max-w-0 truncate font-mono text-xs text-muted-foreground md:table-cell") { space.dir || muted("not on this machine") }
              TableCell(class: "hidden text-muted-foreground lg:table-cell") { space.coordinator || muted }
            end
          end
        end
      end
    end
  end
end
