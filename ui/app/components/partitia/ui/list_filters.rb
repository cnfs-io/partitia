module Partitia
  module Ui
    # A list's filters (Partitia::Ui::List) as a GET form: a search box per text filter, a
    # select per choice or owner filter, two date inputs per date range; Apply submits,
    # Clear (once something is filtered) drops the filters and keeps the sort. Plain HTML,
    # no JavaScript (ADR 0008): the state is the query string.
    #
    #   render Partitia::Ui::ListFilters.new(list: @list)
    class ListFilters < Component
      # action: where the form submits; default the current path
      def initialize(list:, action: nil)
        @list = list
        @action = action
      end

      def view_template
        form(action: action, method: "get", role: "search", class: "mb-4 flex flex-wrap items-end gap-3", data: { list: "filters" }) do
          @list.filters.each { |filter| field(filter) }
          sort = @list.query["sort"]
          input(type: "hidden", name: "sort", value: sort) if sort
          div(class: "flex items-center gap-2") do
            Button(type: :submit, variant: :outline) { t("partitia_ui.list.apply") }
            Link(href: href(@list.clear_query), variant: :ghost, data: { list: "clear" }) { t("partitia_ui.list.clear") } if @list.filtered?
          end
        end
      end

      private

      def action = @action || request.path

      def href(query) = query.empty? ? action : "#{action}?#{query.to_query}"

      def field(filter)
        case filter.kind
        when :text then text_field(filter)
        when :select then select_field(filter)
        when :date_range then date_range_field(filter)
        end
      end

      def text_field(filter)
        div(class: "space-y-1") do
          field_label(filter)
          Input(type: :search, id: field_id(filter), name: filter.name.to_s, value: @list.raw(filter.name), class: "w-56",
                placeholder: (text(filter.placeholder) if filter.placeholder))
        end
      end

      def select_field(filter)
        current = @list.value(filter.name)
        div(class: "space-y-1") do
          field_label(filter)
          NativeSelect(id: field_id(filter), name: filter.name.to_s) do
            option(value: "") { filter.blank ? text(filter.blank) : t("partitia_ui.list.any") }
            filter.choices(@list).each { |value, label| option(value: value, selected: value == current) { label } }
          end
        end
      end

      def date_range_field(filter)
        fieldset(class: "space-y-1") do
          legend(class: "text-xs font-medium text-muted-foreground") { label_text(filter) }
          div(class: "flex items-center gap-1") do
            Input(type: :date, name: filter.from_param, value: @list.raw(filter.from_param), class: "w-40",
                  aria_label: "#{label_text(filter)}: #{t('partitia_ui.list.from')}")
            span(class: "text-muted-foreground", aria_hidden: "true") { "–" }
            Input(type: :date, name: filter.to_param, value: @list.raw(filter.to_param), class: "w-40",
                  aria_label: "#{label_text(filter)}: #{t('partitia_ui.list.to')}")
          end
        end
      end

      def field_label(filter)
        label(for: field_id(filter), class: "block text-xs font-medium text-muted-foreground") { label_text(filter) }
      end

      def field_id(filter) = "list_#{filter.name}"

      def label_text(filter) = filter.label ? text(filter.label) : filter.name.to_s.humanize

      # An i18n key, else the String itself
      def text(key_or_text) = I18n.t(key_or_text, default: key_or_text.to_s)
    end
  end
end
