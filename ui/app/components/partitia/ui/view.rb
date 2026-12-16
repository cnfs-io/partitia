module Partitia
  module Ui
    # The base of a screen (a Phlex view a controller renders: `render
    # Partitia::Ui::Views::Tenants::Index.new(tenants:)`). It renders in the host's
    # layout, which is usually the shell; `page_title` becomes the layout's <title>
    # (content_for :title, as Rails' stock layout reads it).
    class View < Component
      def before_template
        content_for(:title, page_title) if page_title
        super
      end

      private

      def page_title = nil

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
