module Partitia
  module Ui
    # A table's column header that sorts its list (Partitia::Ui::List) by `key`: a link
    # keeping the filters, ascending first, the other way when it already is; aria-sort on
    # the sorted one. A key the list does not sort by (its `if:` is false) is a plain header.
    #
    #   TableHeader { TableRow { render Partitia::Ui::SortHeader.new(list: @list, key: :name, label: "Name") } }
    class SortHeader < Component
      ARROWS = { asc: "↑", desc: "↓" }.freeze

      # attrs: the header cell's (class: "text-right")
      def initialize(list:, key:, label:, **attrs)
        @list = list
        @key = key
        @label = label
        @attrs = attrs
      end

      def view_template
        return TableHead(**@attrs) { @label } unless @list.sorts.any? { |sort| sort.key == @key.to_sym }

        sorted = @list.sorted_by?(@key)
        direction = @list.sort_direction
        TableHead(**@attrs, aria_sort: (sorted ? "#{direction}ending" : nil), data: { sort: @key.to_s }) do
          a(href: href, class: [ "inline-flex items-center gap-1 hover:text-foreground", ("text-foreground" if sorted) ]) do
            plain @label
            span(aria_hidden: "true", class: "w-3 text-xs") { sorted ? ARROWS[direction] : "" }
          end
        end
      end

      private

      def href
        query = @list.sort_query(@key)
        query.empty? ? request.path : "#{request.path}?#{query.to_query}"
      end
    end
  end
end
