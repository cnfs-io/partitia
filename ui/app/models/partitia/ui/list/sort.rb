module Partitia
  module Ui
    class List
      # A sortable column: its key (the param's value), the columns it orders by (blanks
      # last), else `using` (relation, :asc | :desc); the primary key breaks ties
      class Sort
        attr_reader :key

        def initialize(key, columns: [], using: nil, if: nil)
          raise ArgumentError, "sort :#{key} needs columns or using:" if columns.empty? && using.nil?

          @key = key.to_sym
          @columns = columns
          @using = using
          @condition = binding.local_variable_get(:if)
        end

        def enabled? = @condition.nil? || @condition.call

        def apply(relation, direction)
          sorted = @using ? @using.call(relation, direction) : relation.order(*@columns.map { |c| order(relation, c, direction) })
          sorted.order(relation.arel_table[relation.primary_key].public_send(direction))
        end

        private

        def order(relation, column, direction) = TextFilter.attribute(relation, column).public_send(direction).nulls_last
      end
    end
  end
end
