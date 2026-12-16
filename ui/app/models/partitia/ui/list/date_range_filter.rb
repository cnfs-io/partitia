module Partitia
  module Ui
    class List
      # Days from and to (both included, either open): <name>_from and <name>_to, ISO dates.
      # On a datetime column the days are the app's time zone's.
      class DateRangeFilter < Filter
        def initialize(name, column:, **opts)
          super(name, **opts)
          @column = column
        end

        def kind = :date_range

        def from_param = "#{name}_from"

        def to_param = "#{name}_to"

        def param_names = [ from_param, to_param ]

        # A Range of Dates (beginless or endless when one end is open), or nil
        def value(list)
          from = date(list.raw(from_param))
          to = date(list.raw(to_param))
          return if from.nil? && to.nil?

          from, to = to, from if from && to && from > to
          from..to
        end

        private

        def filter(relation, range)
          return relation.where(@column => range) if relation.type_for_attribute(@column.to_s).type == :date

          relation.where(@column => range.begin&.in_time_zone&.beginning_of_day..range.end&.in_time_zone&.end_of_day)
        end

        def date(value)
          Date.iso8601(value) if value
        rescue Date::Error
          nil
        end
      end
    end
  end
end
