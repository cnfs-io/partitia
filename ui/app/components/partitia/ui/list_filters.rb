module Partitia
  module Ui
    # A list's typed filters (Partitia::Ui::List) as a GET form: a select per choice or owner
    # filter, two date inputs per date range, a search box per text filter not drawn elsewhere
    # (ListTable draws the first as RubyUI's DataTableSearch: `except:`). The list's other
    # state (that search, the sort) rides along hidden; the page starts over.
    #
    # A select or a date applies on change: partitia-ui's Stimulus controller
    # (partitia-ui--list-filters, written into the app by partitia:ui:install) submits the form,
    # into the list's Turbo Frame when `frame_id` is given, and hides the Apply button, which
    # does it without JavaScript (or without the controller); blank fields stay out of the URL.
    # Clear (once something is filtered) drops the filters, keeping the sort.
    #
    #   render Partitia::Ui::ListFilters.new(list: @list, frame_id: "leads_list", except: :q)
    class ListFilters < Component
      CONTROLLER = "partitia-ui--list-filters".freeze

      # action: where the form submits (default the current path); frame_id: the Turbo Frame
      # it fills; except: a filter's name drawn elsewhere (kept as a hidden field)
      def initialize(list:, action: nil, frame_id: nil, except: nil)
        @list = list
        @action = action
        @frame_id = frame_id
        @except = except&.to_s
      end

      def view_template
        form(action: action, method: "get", class: "flex flex-wrap items-end gap-3",
             data: { list: "filters", controller: CONTROLLER, action: "change->#{CONTROLLER}#submit formdata->#{CONTROLLER}#compact", turbo_frame: @frame_id }) do
          fields.each { |filter| field(filter) }
          hidden_state
          div(class: "flex items-center gap-2") do
            Button(type: :submit, variant: :outline, data: { list: "apply", "#{CONTROLLER}-target": "apply" }) { t("partitia_ui.list.apply") }
            Link(href: href(@list.clear_query), variant: :ghost, data: { list: "clear" }) { t("partitia_ui.list.clear") } if @list.filtered?
          end
        end
      end

      private

      def fields = @list.filters.reject { |filter| filter.name.to_s == @except }

      def action = @action || request.path

      def href(query) = query.empty? ? action : "#{action}?#{query.to_query}"

      # What the form does not draw: the other search box's term, the sort
      def hidden_state
        drawn = fields.flat_map(&:param_names)
        @list.query.except(*drawn).each { |name, value| input(type: "hidden", name: name, value: value, autocomplete: "off") }
      end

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
