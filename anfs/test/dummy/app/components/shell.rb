# The app's shell: partitia-ui's (Partitia::Ui::Shell: the brand, the :main navigation from the
# registry, the flash, the page) laid out as anfs's own ui is, on RubyUI's Sidebar: the rail down
# the left (Components::Rail: Home, the organisation's Work, Help in the foot), collapsing to its
# icons (its trigger; the choice kept in the sidebar_state cookie) and on a phone a sheet the top
# bar's trigger opens; the top bar holds the organisation picker, the registry's items and the
# theme toggle.
class Components::Shell < Partitia::Ui::Shell
  def view_template(&page)
    SidebarWrapper(class: "bg-background text-foreground") do
      Sidebar(collapsible: :icon, open: sidebar_open?) { render Components::Rail.new }
      SidebarInset(class: "min-w-0") do
        top_bar
        main(id: "main", class: "mx-auto w-full max-w-7xl flex-1 px-4 py-6 sm:px-6 lg:px-8") do
          flash_messages
          content(&page)
        end
      end
    end
  end

  private

  def top_bar
    header(class: "sticky top-0 z-20 flex h-14 shrink-0 items-center gap-2 border-b border-border bg-background/90 px-3 backdrop-blur sm:px-4") do
      SidebarTrigger(class: "-ml-1 size-8", aria_label: "Toggle the menu")
      Separator(orientation: :vertical, class: "mr-1 h-5")
      render Components::OrgPicker.new
      div(class: "ml-auto flex items-center gap-1") do
        main_nav
        grant_badge
        theme_toggle
      end
    end
  end

  # The registry's :main items: icons alone on a phone, their names from md up
  def main_nav
    items = nav_items(:main)
    return if items.empty?

    nav(class: "flex items-center gap-0.5 text-sm", aria_label: "Main") do
      items.each do |item|
        path = item.path_for(view)
        active = current?(path)
        a(href: path, title: label_for(item), aria_current: (active ? "page" : nil), data: { shell_nav: item.id },
          class: [ "inline-flex h-8 items-center gap-2 rounded-md px-2 transition-colors",
                   active ? "bg-muted font-medium text-foreground" : "text-muted-foreground hover:bg-accent hover:text-foreground" ]) do
          render Components::Icon.new(item.icon)
          span(class: "hidden lg:inline") { label_for(item) }
        end
      end
    end
  end

  # What the app may do with anfs: its grant (read: every write is disabled)
  def grant_badge
    writable = Partitia::Anfs.write?
    Badge(variant: (writable ? :warning : :outline), size: :sm, class: "ml-1 hidden gap-1 sm:inline-flex",
          title: (writable ? "partitia_anfs.grant is write: this app can change anfs's records" : "partitia_anfs.grant is read: this app only reads"),
          data: { grant: writable ? "write" : "read" }) do
      render Components::Icon.new(writable ? "terminal" : "lock", class: "size-3")
      span { writable ? "write" : "read only" }
    end
  end

  # RubyUI's ThemeToggle (.dark on <html>, kept in localStorage.theme; the layout's head applies it
  # before the first paint)
  def theme_toggle
    ThemeToggle(class: "size-8 p-0", title: "Light or dark") do
      span(class: "dark:hidden") { render Components::Icon.new("moon") }
      span(class: "hidden dark:inline") { render Components::Icon.new("sun") }
    end
  end

  # The rail open unless the person collapsed it (RubyUI's sidebar controller writes the cookie)
  def sidebar_open? = view.cookies[:sidebar_state] != "false"

  def current?(path)
    here = request.path
    bare = path.split("?").first
    here == bare || (bare != "/" && here.start_with?("#{bare.chomp('/')}/"))
  end
end
