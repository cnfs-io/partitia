# The rail, as anfs's (its views/rail.rb): Home on its own; the Work section labelled with the
# organisation (Spaces, Items with Waiting on you and Questions, Documents with Decisions,
# Reports); Help in the foot. Its entries are partitia-support's navigation registry's (sections
# :rail_home, :rail_work, :rail_foot; an entry's children :"rail.<id>", config/initializers/
# partitia_ui.rb), its counts the controller's (view.rail_counts). Outside an organisation it
# offers the organisations instead.
class Components::Rail < Partitia::Ui::Component
  def view_template
    SidebarHeader(class: "border-b border-sidebar-border") { brand }
    SidebarContent(class: "py-1") do
      if place
        group(nil, :rail_home)
        group(organization&.name || place.org, :rail_work, hint: space_hint)
      else
        organizations_group
      end
    end
    SidebarFooter(class: "border-t border-sidebar-border") do
      SidebarMenu { nav_items(:rail_foot).each { entry(it) } }
    end
  end

  private

  def brand
    a(href: "/", class: "flex h-10 items-center gap-2 rounded-md px-1.5 outline-none focus-visible:ring-2 focus-visible:ring-sidebar-ring",
      data: { shell: "brand" }) do
      span(class: "inline-flex size-7 shrink-0 items-center justify-center rounded-lg bg-sidebar-primary text-sidebar-primary-foreground") do
        render Components::Icon.new("layers", class: "size-4")
      end
      span(class: "flex min-w-0 flex-col leading-tight group-data-[collapsible=icon]:hidden") do
        span(class: "truncate text-sm font-semibold") { "anfs console" }
        span(class: "truncate text-xs text-sidebar-foreground/60") { "on partitia" }
      end
    end
  end

  def group(label, section, hint: nil)
    entries = nav_items(section)
    return if entries.empty?

    SidebarGroup do
      if label
        SidebarGroupLabel(class: "gap-1.5") do
          span(class: "truncate font-semibold uppercase tracking-wider") { label }
          span(class: "truncate font-normal normal-case tracking-normal text-sidebar-foreground/50") { hint } if hint
        end
      end
      SidebarGroupContent { SidebarMenu { entries.each { entry(it) } } }
    end
  end

  def entry(item)
    path = item.path_for(view)
    children = nav_items(:"rail.#{item.id}")
    SidebarMenuItem(data: { rail: item.id }) do
      SidebarMenuButton(as: :a, href: path, active: current?(item, path), title: label(item),
                        aria_current: (current?(item, path) ? "page" : nil)) do
        render Components::Icon.new(item.icon)
        span { label(item) }
      end
      count(item)
      if children.any?
        SidebarMenuSub do
          children.each do |child|
            child_path = child.path_for(view)
            li(class: "relative", data: { rail: child.id }) do
              SidebarMenuSubButton(as: :a, href: child_path, active: current?(child, child_path),
                                   aria_current: (current?(child, child_path) ? "page" : nil)) do
                span { label(child) }
              end
              count(child, sub: true)
            end
          end
        end
      end
    end
  end

  # An entry's count (the rail's counts, by id): amber when it waits on the person
  def count(item, sub: false)
    n = view.rail_counts[item.id]
    return unless n.to_i.positive?

    span(class: [ "pointer-events-none absolute right-1 flex h-5 min-w-5 items-center justify-center rounded-md px-1 text-xs font-semibold tabular-nums",
                  "bg-warning/15 text-warning group-data-[collapsible=icon]:hidden", sub ? "top-1" : "top-1.5" ],
         data: { count: item.id }) { n.to_s }
  end

  def organizations_group
    orgs = view.organizations
    SidebarGroup do
      SidebarGroupLabel { span(class: "font-semibold uppercase tracking-wider") { "Organisations" } }
      SidebarGroupContent do
        SidebarMenu do
          orgs.each do |org|
            SidebarMenuItem do
              SidebarMenuButton(as: :a, href: org.path, title: org.name) do
                span(class: "inline-flex size-4 shrink-0 items-center justify-center rounded bg-sidebar-primary text-[10px] font-bold text-sidebar-primary-foreground") { org.initial }
                span { org.name }
              end
            end
          end
        end
      end
    end
  end

  def place = view.current_place

  def organization = view.current_organization

  # In a sub-space, which one (the rail's paths are its)
  def space_hint = place.root? ? nil : place.segments.join("/")

  def nav_items(section) = Partitia::Support.navigation.items(section, context: :default, view:)

  def label(item) = t(item.label, default: item.label.to_s.split(".").last.humanize)

  # The page is the entry's (its path, query and all), or under it; a child's query decides it
  def current?(item, path)
    bare, query = path.split("?", 2)
    here = request.path
    if query
      here == bare && request.query_string.include?(query)
    elsif item.id == :home
      here == bare
    else
      (here == bare || here.start_with?("#{bare}/")) && !child_current?(item)
    end
  end

  def child_current?(item)
    nav_items(:"rail.#{item.id}").any? { |child| child.path_for(view).then { |p| p.include?("?") && current?(child, p) } }
  end
end
