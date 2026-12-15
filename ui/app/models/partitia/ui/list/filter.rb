module Partitia
  module Ui
    class List
      # A declared filter: its name (the param), label and placeholder (i18n keys or
      # Strings, read by ListFilters) and `if:` (a callable: false leaves it out)
      class Filter
        attr_reader :name, :label, :placeholder

        def initialize(name, label: nil, placeholder: nil, if: nil)
          @name = name.to_sym
          @label = label
          @placeholder = placeholder
          @condition = binding.local_variable_get(:if)
        end

        def enabled? = @condition.nil? || @condition.call

        # What ListFilters draws: :text, :select, :date_range
        def kind = raise(NotImplementedError)

        # The query params it reads
        def param_names = [ name.to_s ]

        # Its value in `list`'s params, validated, or nil
        def value(list) = raise(NotImplementedError)

        # `relation` filtered by `value` (nil: unfiltered)
        def apply(relation, value, _list) = value.nil? ? relation : filter(relation, value)

        private

        def call(callable, list) = callable.arity.zero? ? callable.call : callable.call(list)
      end
    end
  end
end
