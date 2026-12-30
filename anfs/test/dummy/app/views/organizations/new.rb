# Making an organisation: its root space from every tool's defaults (wsm new <name>, committed).
# A write: the form is disabled under the read grant, and says so.
class Views::Organizations::New < Views::Page
  def initialize(writable:, name: nil, error: nil)
    @writable = writable
    @name = name
    @error = error
  end

  def page_title = "New organisation"

  def view_template
    header("New organisation", crumbs: [ [ "Organisations", "/organizations" ], [ "New", nil ] ],
           description: "An organisation starts as its root space, made from every tool's defaults (wsm new).")
    Card(class: "max-w-lg") do
      CardContent(class: "space-y-4 pt-6") do
        form_for_action(action: "/new", class: "space-y-4") do
          fieldset(disabled: !@writable, class: "space-y-4 disabled:opacity-60") do
            div(class: "space-y-1.5") do
              label(for: "name", class: "text-sm font-medium") { "Name" }
              Input(id: "name", name: "name", value: @name, placeholder: "acme", autocomplete: "off", aria_invalid: (@error ? "true" : nil),
                    aria_describedby: "name-hint")
              p(id: "name-hint", class: (@error ? "text-sm text-destructive" : "text-xs text-muted-foreground")) do
                @error || "Lowercase letters, digits and -, a letter first. It is the first part of every space's name."
              end
            end
            Button(type: :submit) { "Make it" }
          end
          read_only_note("Making an organisation") unless @writable
        end
      end
    end
  end
end
