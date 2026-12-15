module Partitia
  module Ui
    class List
      # Contains: a named scope given the term, or any of the columns LIKE %term% (Arel's
      # case-insensitive match: LIKE on SQLite and MySQL, ILIKE on Postgres)
      class TextFilter < Filter
        MAX_LENGTH = 100

        def initialize(name, columns: nil, scope: nil, **opts)
          raise ArgumentError, "text :#{name} needs columns: or scope:" if columns.blank? && scope.nil?

          super(name, **opts)
          @columns = Array(columns)
          @scope = scope
        end

        def kind = :text

        def value(list) = list.raw(name)&.first(MAX_LENGTH)

        def self.contains(relation, columns, term)
          pattern = "%#{ActiveRecord::Base.sanitize_sql_like(term)}%"
          relation.where(columns.map { |column| attribute(relation, column).matches(pattern, "\\") }.reduce(:or))
        end

        def self.attribute(relation, column) = column.is_a?(Arel::Attributes::Attribute) ? column : relation.arel_table[column]

        private

        def filter(relation, value) = @scope ? relation.public_send(@scope, value) : self.class.contains(relation, @columns, value)
      end
    end
  end
end
