module Partitia
  module Ui
    class List
      # One of a fixed set of choices (an enum, a stage, a status). A value not among the
      # choices is ignored, so the param never reaches the query unchecked.
      class SelectFilter < Filter
        # blank: the label of the no-choice option (i18n key or String), when not "any"
        attr_reader :blank

        def initialize(name, choices:, column: name, apply: nil, otherwise: nil, blank: nil, **opts)
          super(name, **opts)
          @choices = choices
          @column = column
          @apply = apply
          @otherwise = otherwise
          @blank = blank
        end

        def kind = :select

        # [[value (a String), label], ...]
        def choices(list) = call(@choices, list).map { |value, label| [ value.to_s, label ] }

        def value(list)
          raw = list.raw(name)
          raw if raw && choices(list).any? { |value, _| value == raw }
        end

        def apply(relation, value, _list)
          return filter(relation, value) if value

          @otherwise ? @otherwise.call(relation) : relation
        end

        private

        def filter(relation, value) = @apply ? @apply.call(relation, value) : relation.where(@column => value)
      end
    end
  end
end
