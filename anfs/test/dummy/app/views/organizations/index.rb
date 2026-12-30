# The organisation picker: every organisation wsm knows (the first segment of its spaces), each a
# card with its root space's state and its spaces; New organisation (wsm new) beside the title
class Views::Organizations::Index < Views::Page
  def initialize(organizations:)
    @organizations = organizations
  end

  def page_title = "Organisations"

  def view_template
    header("Choose an organisation", description: "The organisations of this machine's spaces (wsm). Each has a Home, its spaces and its records.") do
      Link(href: "/new", variant: :outline, size: :sm, class: "gap-1.5") { icon("plus"); plain "New organisation" }
    end
    if @organizations.empty?
      render Components::EmptyState.new(title: "No organisations", description: "wsm knows no spaces on this machine. wsm new <org> makes one.", icon: "building")
      return
    end

    div(class: "grid gap-4 sm:grid-cols-2 xl:grid-cols-3") { @organizations.each { card(it) } }
  end

  private

  def card(org)
    root = org.root
    a(href: org.path, class: "group flex flex-col rounded-xl border border-border bg-card p-5 shadow-xs transition-all hover:-translate-y-0.5 hover:border-foreground/20 hover:shadow-md focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring",
      data: { organization: org.name }) do
      div(class: "flex items-start gap-3") do
        span(class: "inline-flex size-10 shrink-0 items-center justify-center rounded-lg bg-primary text-base font-bold text-primary-foreground") { org.initial }
        div(class: "min-w-0 flex-1") do
          p(class: "truncate text-base font-semibold") { org.name }
          p(class: "truncate font-mono text-xs text-muted-foreground") { root&.dir || "no root space" }
        end
        status(:space, root.status) if root
      end
      div(class: "mt-4 flex flex-wrap gap-1.5") do
        org.spaces.reject { it.space == org.name }.first(6).each do |space|
          span(class: "rounded-md bg-muted px-2 py-0.5 text-xs text-muted-foreground") { space.space.delete_prefix("#{org.name}/") }
        end
      end
      div(class: "mt-auto flex items-center justify-between pt-4 text-xs text-muted-foreground") do
        span { "#{org.spaces.size} #{org.spaces.size == 1 ? 'space' : 'spaces'} · #{org.installed.size} installed" }
        span(class: "inline-flex items-center gap-1 font-medium text-foreground opacity-0 transition-opacity group-hover:opacity-100") { plain "Open"; icon("chevron-right", class: "size-3.5") }
      end
    end
  end
end
