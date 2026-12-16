module Partitia
  module Ui
    # The base of a screen (a Phlex view a controller renders: `render
    # Partitia::Ui::Views::Tenants::Index.new(tenants:)`). It renders in the host's
    # layout, which is usually the shell; `page_title` becomes the layout's <title>
    # (content_for :title, as Rails' stock layout reads it). It brings the form fields
    # (FormHelpers) and the small helpers a screen shares: the page header, a date, a muted
    # dash, filter pills and a delete button.
    class View < Component
      include FormHelpers

      def before_template
        content_for(:title, page_title) if page_title
        super
      end

      private

      def page_title = nil

      # Where the shared helpers' words are (form.save, form.cancel, form.errors, delete,
      # filter): an engine's base gives its own locale's scope
      def i18n_scope = "partitia_ui"

      # A date (or time) in the long format, or nil
      def date(value) = value && I18n.l(value.to_date, format: :long)

      # A blank value's stand-in
      def muted(text = "—") = span(class: "text-muted-foreground") { text }

      # A link row of pills, one current: options are [value, label, href]; the pill whose
      # value is `current` is the page's (a nil value is the unfiltered pill)
      def filter_pills(current:, options:)
        nav(class: "mb-4 flex flex-wrap gap-2", aria_label: t("#{i18n_scope}.filter")) do
          options.each { |value, label, href| pill(href, label, current == value) }
        end
      end

      # One pill: a link, the page's when active
      def pill(href, label, active)
        a(href: href, aria_current: (active ? "page" : nil),
          class: [ "rounded-full border px-3 py-1 text-sm transition-colors",
                   active ? "border-primary bg-primary text-primary-foreground" : "border-border hover:bg-accent" ]) { label }
      end

      # A delete form's button (DELETE, with Turbo's confirm)
      def delete_button(path, confirm:)
        form_for_action(action: path, method: :delete, class: "inline", data: { turbo_confirm: confirm }) do
          Button(type: :submit, variant: :ghost, class: "text-destructive") { t("#{i18n_scope}.delete") }
        end
      end

      # The host's fields for a record's show screen (Partitia::Ui.host_fields): { label =>
      # value }, for the screen's details slot
      def host_show_fields(record) = HostFields.show(record).to_h

      # The host's fields for a record's form: [HostFields::Field (name, type)], for the
      # screen's form slot to draw with its own inputs
      def host_form_fields(record) = HostFields.form(record.class)

      # The page's heading row: a title, an optional description, and actions on the right.
      def page_header(title, description: nil, &actions)
        div(class: "mb-6 flex flex-wrap items-end justify-between gap-4") do
          div(class: "space-y-1") do
            Heading(level: 1, class: "text-2xl lg:text-2xl") { title }
            Text(size: "2", weight: "muted") { description } if description
          end
          div(class: "flex items-center gap-2", &actions) if actions
        end
      end
    end
  end
end
