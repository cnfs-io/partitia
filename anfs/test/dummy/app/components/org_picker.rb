# The organisation picker in the top bar (anfs's ui has the same): the organisation the page is in,
# and a menu of every organisation wsm knows (its spaces' count), then all of them and New.
# RubyUI's DropdownMenu.
class Components::OrgPicker < Partitia::Ui::Component
  def view_template
    current = view.current_organization
    orgs = view.organizations
    DropdownMenu(options: { placement: "bottom-start" }) do
      DropdownMenuTrigger(class: "w-auto") do
        Button(variant: :ghost, size: :sm, class: "h-9 gap-2 px-2", data: { org_picker: current&.name || "none" },
               aria_label: "Choose an organisation") do
          if current
            avatar(current.initial)
          else
            render Components::Icon.new("building", class: "size-4 text-muted-foreground")
          end
          span(class: "max-w-40 truncate font-medium") { current&.name || "Choose an organisation" }
          render Components::Icon.new("chevrons-up-down", class: "size-3.5 text-muted-foreground")
        end
      end
      DropdownMenuContent(class: "w-64") do
        DropdownMenuLabel(class: "text-xs font-medium text-muted-foreground") { "Organisations" }
        if orgs.empty?
          div(class: "px-2 py-1.5 text-sm text-muted-foreground") { "anfs did not answer" }
        end
        orgs.each do |org|
          DropdownMenuItem(href: org.path, class: "gap-2", data: { org: org.name }) do
            avatar(org.initial)
            span(class: "flex-1 truncate") { org.name }
            span(class: "text-xs tabular-nums text-muted-foreground") { pluralize_spaces(org.spaces.size) }
            render Components::Icon.new("check", class: "size-4") if org.name == current&.name
          end
        end
        DropdownMenuSeparator()
        DropdownMenuItem(href: "/organizations", class: "gap-2") do
          render Components::Icon.new("building", class: "size-4 text-muted-foreground")
          span { "All organisations" }
        end
        DropdownMenuItem(href: "/new", class: "gap-2") do
          render Components::Icon.new("plus", class: "size-4 text-muted-foreground")
          span { "New organisation" }
        end
      end
    end
  end

  private

  def avatar(letter)
    span(class: "inline-flex size-6 shrink-0 items-center justify-center rounded-md bg-primary text-xs font-bold text-primary-foreground") { letter }
  end

  def pluralize_spaces(n) = n == 1 ? "1 space" : "#{n} spaces"
end
