# A list's filters, as anfs's lists have them (its views/filter_sidebar.rb): a search box, then a
# facet each, its values as checkboxes with their counts. A plain GET form (the list's state is in
# the URL, so a filtered list is a link); it submits as a box is ticked (a one-line inline
# handler: no controller needed), with Apply for no JavaScript. On a phone it folds into a closed
# <details> above the list.
class Components::FilterSidebar < Partitia::Ui::Component
  # list: a RecordList; action: the list's path; placeholder: the search box's
  def initialize(list:, action:, placeholder: "Search…")
    @list = list
    @action = action
    @placeholder = placeholder
  end

  def view_template
    details(class: "group/filters rounded-xl border border-border bg-card lg:border-0 lg:bg-transparent",
            data: { filters: true }) do
      summary(class: "flex cursor-pointer list-none items-center justify-between px-4 py-3 text-sm font-semibold lg:hidden") do
        span(class: "inline-flex items-center gap-2") do
          render Components::Icon.new("filter")
          plain "Filters"
          span(class: "text-xs font-normal text-muted-foreground") { "(#{active_count} on)" } if active_count.positive?
        end
        render Components::Icon.new("chevrons-up-down", class: "size-4 text-muted-foreground")
      end
      form(action: @action, method: "get", class: "space-y-5 px-4 pb-4 lg:px-0 lg:pb-0", role: "search",
           data: { controller: "filters", action: "change->filters#submit formdata->filters#compact" }) do
        input(type: "hidden", name: "sort", value: @list.params[:sort]) if @list.params[:sort].is_a?(String)
        input(type: "hidden", name: "direction", value: @list.params[:direction]) if @list.params[:direction].is_a?(String)
        div(class: "relative") do
          render Components::Icon.new("search", class: "pointer-events-none absolute left-2.5 top-2.5 size-4 text-muted-foreground")
          Input(type: "search", name: "q", value: @list.q, placeholder: @placeholder, class: "pl-8", aria_label: "Search")
        end
        @list.facets.each { facet(it) }
        div(class: "flex items-center gap-2") do
          Button(type: :submit, size: :sm, variant: :secondary, data: { filters_target: "apply" }) { "Apply" }
          a(href: @action, class: "text-xs font-medium text-muted-foreground hover:text-foreground", data: { clear: true }) { "Reset filters" } if @list.filtered?
        end
      end
    end
  end

  private

  def facet(facet)
    values = @list.facet(facet.key)
    return if values.empty?

    fieldset(data: { facet: facet.key }) do
      legend(class: "mb-2 text-xs font-semibold uppercase tracking-wider text-muted-foreground") { facet.label }
      # A facet with a default (state: open) is in the URL whatever is ticked, so unticking every box
      # means all, not the default (the filters controller drops it when a box is ticked)
      input(type: "hidden", name: "#{facet.key}[]", value: "") if facet.default.any?
      ul(class: [ "space-y-0.5", (values.size > 8 ? "max-h-64 overflow-y-auto pr-1" : nil) ]) do
        values.each do |value, count, selected|
          li do
            label(class: "flex cursor-pointer items-center gap-2 rounded-md px-1.5 py-1 text-sm hover:bg-accent/60") do
              input(type: "checkbox", name: "#{facet.key}[]", value:, checked: selected,
                    class: "size-4 shrink-0 rounded border-input accent-primary")
              span(class: [ "flex-1 truncate", (count.zero? && !selected ? "text-muted-foreground" : nil) ]) { label_for(facet.key, value) }
              span(class: "text-xs tabular-nums text-muted-foreground") { count.to_s }
            end
          end
        end
      end
    end
  end

  def label_for(key, value) = key == :needs && value == "person" ? "you" : value.to_s

  def active_count = @list.facets.count { @list.params.key?(it.key) } + (@list.q.present? ? 1 : 0)
end
