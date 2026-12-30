# A sortable column's head: a link that sorts by its key (ascending, then descending), the
# filters kept, the page dropped; aria-sort on the column the list is sorted by
class Components::SortHead < Partitia::Ui::Component
  def initialize(list:, key:, label:, action:, class: nil)
    @list = list
    @key = key.to_s
    @label = label
    @action = action
    @class = binding.local_variable_get(:class)
  end

  def view_template
    sorted = @list.sort_key == @key
    direction = sorted && @list.direction == "asc" ? "desc" : "asc"
    TableHead(class: @class, aria_sort: (sorted ? (@list.direction == "asc" ? "ascending" : "descending") : nil)) do
      a(href: "#{@action}?#{@list.to_query(sort: @key, direction:, page: nil)}",
        class: [ "inline-flex items-center gap-1 hover:text-foreground", (sorted ? "text-foreground" : nil) ]) do
        plain @label
        if sorted
          render Components::Icon.new(@list.direction == "asc" ? "arrow-up" : "arrow-down", class: "size-3.5")
        else
          render Components::Icon.new("sort", class: "size-3.5 opacity-40")
        end
      end
    end
  end
end
