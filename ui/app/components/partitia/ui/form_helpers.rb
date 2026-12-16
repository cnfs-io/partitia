module Partitia
  module Ui
    # A screen's form fields, for a record (ActiveModel): a labelled control with the record's
    # errors under it, drawn with the host's RubyUI kit. Partitia::Ui::View includes it.
    #
    #   form_for_action(action: path, method: :patch) do
    #     form_errors(@deal)
    #     text_field(@deal, :name, required: true)
    #     text_field(@deal, :amount, type: :number, step: "0.01")
    #     select_field(@deal, :stage_id, stages.map { |s| [ s.id, s.name ] }, blank: "None")
    #     text_area(@deal, :notes)
    #     form_actions(cancel: deals_path)
    #   end
    #
    # The words (save, cancel, the errors' count) are the screen's i18n_scope's: an engine's
    # base sets it to its own, and its locale gives form.save, form.cancel and form.errors.
    module FormHelpers
      private

      # The record's errors above the form (on a 422)
      def form_errors(record)
        return if record.errors.empty?

        Alert(variant: :destructive, class: "mb-6", id: "form_errors") do
          AlertTitle { t("#{i18n_scope}.form.errors", count: record.errors.count) }
          AlertDescription do
            ul(class: "list-disc pl-5") { record.errors.full_messages.each { |message| li { message } } }
          end
        end
      end

      # A labelled control: yields the control's id, its param name (record[attr] unless
      # given) and whether the attribute has errors
      def field(record, attr, label: nil, hint: nil, name: nil, id: nil, &control)
        id ||= field_id(record, attr)
        errors = record.errors[attr]
        div(class: "space-y-2") do
          label(for: id, class: "text-sm font-medium leading-none") { label || record.class.human_attribute_name(attr) }
          control.call(id, name || field_name(record, attr), errors.any?)
          p(class: "text-sm text-destructive") { errors.to_sentence.upcase_first } if errors.any?
          p(class: "text-xs text-muted-foreground") { hint } if hint
        end
      end

      def text_field(record, attr, type: :text, required: false, step: nil, **opts)
        field(record, attr, **opts) do |id, name, invalid|
          Input(type: type, id: id, name: name, value: input_value(record.public_send(attr)), required: required, step: step,
                autocomplete: "off", aria_invalid: (invalid ? "true" : nil), class: (invalid ? "border-destructive" : nil))
        end
      end

      def text_area(record, attr, rows: 4, **opts)
        field(record, attr, **opts) do |id, name, _invalid|
          Textarea(id: id, name: name, rows: rows) { record.public_send(attr) }
        end
      end

      # choices: [[value, label], ...]; blank: the empty option's label, or nil for none
      def select_field(record, attr, choices, blank: nil, **opts)
        current = record.public_send(attr).to_s
        field(record, attr, **opts) do |id, name, _invalid|
          full_width do
            NativeSelect(id: id, name: name) do
              option(value: "") { blank } if blank
              choices.each { |value, text| option(value: value, selected: current == value.to_s) { text } }
            end
          end
        end
      end

      # RubyUI's NativeSelect wraps the select in a w-fit div: stretch it to the field
      def full_width(&) = div(class: "[&>div]:w-full", &)

      def form_actions(cancel:)
        div(class: "flex items-center gap-2 pt-2") do
          Button(type: :submit) { t("#{i18n_scope}.form.save") }
          Link(href: cancel, variant: :ghost) { t("#{i18n_scope}.form.cancel") }
        end
      end

      # What an input shows: decimals in plain notation (BigDecimal's to_s is 0.1e4), dates as
      # ISO, anything else (a Float, which Phlex refuses as an attribute) as its string
      def input_value(value)
        case value
        when BigDecimal then value.to_s("F").delete_suffix(".0")
        when Date then value.iso8601
        else value&.to_s
        end
      end

      # The record's params key (deal: deal[name]); a screen overrides it for a model whose
      # key clashes with Rails' own params (action, controller)
      def param_key(record) = record.model_name.param_key

      def field_id(record, attr) = "#{param_key(record)}_#{attr}"

      def field_name(record, attr) = "#{param_key(record)}[#{attr}]"
    end
  end
end
