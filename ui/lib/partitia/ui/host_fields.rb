module Partitia
  module Ui
    # Host fields on an engine's screens (support D9): a host that adds columns (or methods) to
    # an engine model declares which its show and form screens display, by the model's name,
    # in config/initializers/partitia_ui.rb:
    #
    #   Partitia::Ui.host_fields "Appwork::Crm::Contact",
    #     show: [ :lgat_referral_source, { lgat_enrolled: ->(contact) { contact.enrolled? ? "Yes" : "No" } } ],
    #     form: [ :lgat_referral_source, { lgat_notes: :textarea } ]
    #
    # show: attribute (or method) names, or name => callable(record) for the value shown.
    # form: attribute names (a text input), or name => an input type (TYPES). Labels are the
    # model's human_attribute_name (the host's i18n). An engine screen built on
    # Partitia::Ui::View renders them in its show and form slots (host_show_fields,
    # host_form_fields), and its controller permits HostFields.permitted(Model).
    module HostFields
      TYPES = %i[text email tel url number date textarea].freeze

      Field = Data.define(:name, :type)

      class << self
        # model name => { show: { name => value callable }, form: [Field] }
        def registry = (@registry ||= {})

        def register(model, show: [], form: [])
          raise ArgumentError, "host_fields: give the model's name (a String), not #{model.inspect}" unless model.is_a?(String)

          entry = (registry[model.delete_prefix("::")] ||= { show: {}, form: [] })
          normalize(show).each do |name, value|
            entry[:show][name] = value.nil? ? ->(record) { record.public_send(name) } : callable!(name, value)
          end
          normalize(form).each do |name, type|
            type = (type || :text).to_sym
            raise ArgumentError, "host_fields #{model}.#{name}: type #{type.inspect} is not one of #{TYPES.join(', ')}" unless TYPES.include?(type)

            entry[:form].reject! { |field| field.name == name }
            entry[:form] << Field.new(name: name, type: type)
          end
          entry
        end

        # [[label, value], ...] for a record's show screen
        def show(record)
          lookup(record.class, :show).map { |name, value| [ record.class.human_attribute_name(name), value.call(record) ] }
        end

        # [Field, ...] for a model's form
        def form(model) = lookup(model, :form)

        # The form's names, for the engine controller's permitted params
        def permitted(model) = form(model).map(&:name)

        def reset! = (@registry = nil)

        private

        # The model's entry, else its superclass's (STI)
        def lookup(model, slot)
          model.ancestors.each do |ancestor|
            break if defined?(::ActiveRecord::Base) && ancestor == ::ActiveRecord::Base
            next unless ancestor.is_a?(Class) && ancestor.name

            entry = registry[ancestor.name]
            return entry[slot] if entry
          end
          slot == :show ? {} : []
        end

        def normalize(list)
          Array(list).flat_map { |item| item.is_a?(Hash) ? item.to_a : [ [ item, nil ] ] }.map { |name, value| [ name.to_sym, value ] }
        end

        def callable!(name, value)
          raise ArgumentError, "host_fields show #{name}: give a callable (record) -> value" unless value.respond_to?(:call)

          value
        end
      end
    end

    def self.host_fields(model, show: [], form: []) = HostFields.register(model, show: show, form: form)
  end
end
