# A space's Home (/anfs, the organisation's root space; /anfs/marketing, a sub-space), as anfs's:
# what waits on the person first (items, then questions), its spaces, its latest reports. The
# panels load after the page, each into its Turbo Frame (a skeleton meanwhile: the toolkit's
# verbs take a second or two).
class Views::Home::Show < Views::Page
  include Phlex::Rails::Helpers::TurboFrameTag

  def initialize(place:, organization:, space:, children:, counts:)
    @place = place
    @organization = organization
    @space = space
    @children = children
    @counts = counts
  end

  def page_title = @place.root? ? @organization.name : @place.space

  def view_template
    header(@place.root? ? @organization.name : @place.segments.last, place: @place,
           eyebrow: @place.root? ? "Organisation" : "Space", description: @space&.dir) do
      status(:space, @space.status, style: :badge) if @space
    end

    return no_root if @space.nil?

    stats
    div(class: "grid grid-cols-1 gap-6 lg:grid-cols-3") do
      div(class: "min-w-0 space-y-6 lg:col-span-2") do
        panel("waiting", "Waiting on you", @place.path("items") + "?needs%5B%5D=person")
        panel("questions", "Questions for you", @place.path("questions"))
      end
      div(class: "min-w-0 space-y-6") do
        spaces_card
        panel("reports", "Latest reports", @place.path("reports"))
      end
    end
  end

  private

  def stats
    div(class: "mb-6 grid grid-cols-2 gap-3 md:grid-cols-4") do
      stat("Waiting on you", @counts[:waiting], @place.path("items") + "?needs%5B%5D=person", "inbox", attention: true)
      stat("Open questions", @counts[:questions], @place.path("questions"), "help-circle", attention: true)
      stat("Spaces", @children.size, @place.path("spaces"), "spaces")
      stat("Installed", @organization.installed.size, "/admin/spaces", "circle-check", of: @organization.spaces.size)
    end
  end

  def stat(label, value, href, icon_name, attention: false, of: nil)
    a(href:, class: "group rounded-xl border border-border bg-card p-4 transition-colors hover:border-foreground/20 hover:bg-accent/40",
      data: { stat: label.parameterize }) do
      div(class: "flex items-center justify-between text-muted-foreground") do
        span(class: "text-xs font-medium") { label }
        icon(icon_name, class: [ "size-4", (attention && value.to_i.positive? ? "text-warning" : nil) ])
      end
      div(class: "mt-2 flex items-baseline gap-1") do
        span(class: [ "text-2xl font-semibold tabular-nums", (attention && value.to_i.positive? ? "text-warning" : nil) ]) { value.nil? ? "—" : value.to_s }
        span(class: "text-sm text-muted-foreground") { "of #{of}" } if of
      end
    end
  end

  # A panel: its card, its rows in a lazy Turbo Frame (Views::Home::Panel), a skeleton until then
  def panel(key, title, href)
    Card(class: "overflow-hidden", data: { panel: key }) do
      CardHeader(class: "flex flex-row items-center justify-between gap-2 space-y-0 border-b border-border px-4 py-3") do
        CardTitle(class: "text-sm font-semibold") { title }
        a(href:, class: "text-xs font-medium text-muted-foreground hover:text-foreground") { "View all" }
      end
      turbo_frame_tag("panel-#{key}", src: "/panels/#{key}?at=#{CGI.escape(@place.path)}", loading: "lazy") do
        div(class: "divide-y divide-border", aria_busy: "true", aria_label: "Loading") do
          3.times do
            div(class: "flex items-center gap-3 px-4 py-3") do
              Skeleton(class: "h-4 w-20")
              Skeleton(class: "h-4 flex-1")
              Skeleton(class: "h-4 w-12")
            end
          end
        end
      end
    end
  end

  def spaces_card
    Card(data: { panel: "spaces" }) do
      CardHeader(class: "flex flex-row items-center justify-between gap-2 space-y-0 border-b border-border px-4 py-3") do
        CardTitle(class: "text-sm font-semibold") { "Spaces" }
        a(href: @place.path("spaces"), class: "text-xs font-medium text-muted-foreground hover:text-foreground") { "View all" }
      end
      if @children.empty?
        p(class: "px-4 py-6 text-sm text-muted-foreground") { "No spaces under #{@place.space}." }
      else
        ul(class: "divide-y divide-border") do
          @children.each do |space|
            li do
              a(href: Place.for_space(space.space), class: "flex items-center gap-3 px-4 py-2.5 text-sm hover:bg-accent/50") do
                icon("spaces", class: "size-4 text-muted-foreground")
                span(class: "flex-1 truncate font-medium") { space.space.split("/").last }
                status(:space, space.status)
              end
            end
          end
        end
      end
    end
  end

  # An organisation with no root space (cnfs: only cnfs/partitia, ...): its spaces are its work
  def no_root
    Alert(class: "mb-6") do
      icon("spaces")
      AlertTitle { "#{@organization.name} has no root space" }
      AlertDescription { "Its work is in its spaces: choose one. (A root space is the one named as the organisation.)" }
    end
    div(class: "grid gap-3 sm:grid-cols-2 lg:grid-cols-3") do
      @organization.spaces.each do |space|
        a(href: Place.for_space(space.space), class: "rounded-xl border border-border bg-card p-4 transition-colors hover:bg-accent/40",
          data: { space: space.space }) do
          div(class: "flex items-center justify-between gap-2") do
            span(class: "truncate font-medium") { space.space }
            status(:space, space.status)
          end
          p(class: "mt-1 truncate font-mono text-xs text-muted-foreground") { space.dir || "not on this machine" }
        end
      end
    end
  end
end
