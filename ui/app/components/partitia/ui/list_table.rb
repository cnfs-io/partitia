module Partitia
  module Ui
    # A list (Partitia::Ui::List) on RubyUI's DataTable family: a Turbo Frame around a toolbar
    # (DataTableSearch for the list's first text filter, debounced; ListFilters for the rest,
    # applied on change), the table (its header cells from #sort_head: DataTableSortHead for a
    # sortable key) and a pagination bar (how many, DataTablePagination over the list's pagy).
    #
    #   render Partitia::Ui::ListTable.new(list: @list, id: "leads") do |table|
    #     TableHeader { TableRow { table.sort_head(:name, "Name"); TableHead { "Owner" } } }
    #     TableBody { @list.records.each { |lead| ... } }
    #   end
    #
    # Every control is a GET (forms and links), so it works without JavaScript; with Turbo
    # and the app's Stimulus controllers (partitia:ui:install writes RubyUI's and
    # partitia-ui's) the search and the filters swap only the frame. The frame is DataTable's
    # markup with data-turbo-action="advance", so the address bar keeps the list's state
    # (DataTable takes no attributes for its frame). Sort and page links leave the frame
    # (target _top): a whole-page visit, as DataTable has it.
    class ListTable < Component
      register_element :turbo_frame, tag: "turbo-frame"

      SORT_HEAD_CLASS = "text-foreground whitespace-nowrap".freeze # DataTableSortHead's

      # id: the table's (the frame is "<id>_list"); path: where the controls go (default the
      # current path); search_placeholder: the search box's (i18n key or String; default the
      # search filter's placeholder); note: a line after the count (a total)
      def initialize(list:, id:, path: nil, search_placeholder: nil, note: nil)
        @list = list
        @id = id
        @path = path
        @search_placeholder = search_placeholder
        @note = note
      end

      def view_template(&block)
        turbo_frame(id: frame_id, target: "_top", data: { turbo_action: "advance" }) do
          div(class: "w-full space-y-4", data: { controller: "ruby-ui--data-table", list: "table" }) do
            toolbar
            Card(class: "overflow-hidden") { Table(id: @id) { yield(self) if block } }
            pagination_bar
          end
        end
      end

      # A column header: DataTableSortHead when the list sorts by `key` (sort and direction in
      # the query, the filters kept, the page dropped; asc, desc, then the list's default),
      # else a plain one. aria-sort marks the column the list is sorted by, the default too.
      def sort_head(key, label, **attrs)
        return TableHead(**attrs) { label } unless @list.sortable?(key)

        aria_sort = ("#{@list.sort_direction}ending" if @list.sorted_by?(key))
        # DataTableSortHead's own class is replaced by a given one, not merged: keep it
        attrs[:class] = [ SORT_HEAD_CLASS, attrs[:class] ].join(" ") if attrs[:class]
        DataTableSortHead(column_key: key.to_s, label: label, sort: @list.requested_sort, direction: @list.requested_direction,
                          path: path, query: @list.query, aria_sort: aria_sort, data: { sort: key.to_s }, **attrs)
      end

      private

      def frame_id = "#{@id}_list"

      def path = @path || request.path

      def toolbar
        DataTableToolbar(class: "flex-wrap items-end justify-start gap-3") do
          search = @list.search_filter
          search_box(search) if search
          render ListFilters.new(list: @list, action: path, frame_id: frame_id, except: search&.name)
        end
      end

      def search_box(filter)
        placeholder = @search_placeholder || filter.placeholder || filter.label
        DataTableSearch(path: path, name: filter.name.to_s, value: @list.raw(filter.name), frame_id: frame_id,
                        placeholder: (text(placeholder) if placeholder), preserved_params: @list.query.except(filter.name.to_s),
                        role: "search", aria_label: (text(filter.label) if filter.label), class: "w-full max-w-sm sm:w-72 sm:flex-none")
      end

      def pagination_bar
        pagy = @list.pagy
        DataTablePaginationBar do
          p(class: "text-sm text-muted-foreground", data: { list: "count" }) do
            plain t("partitia_ui.list.showing", from: pagy.from, to: pagy.to, count: pagy.count) if pagy.count.positive?
            plain " · #{@note}" if @note && pagy.count.positive?
          end
          DataTablePagination(pagy: pagy, path: path, query: @list.query, prev_label: t("partitia_ui.list.previous"),
                              next_label: t("partitia_ui.list.next"))
        end
      end

      # An i18n key, else the String itself
      def text(key_or_text) = I18n.t(key_or_text, default: key_or_text.to_s)
    end
  end
end
