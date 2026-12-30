# A list's pages: "51–100 of 460" and RubyUI's Pagination (previous, pagy's series of the pages,
# next), the filters kept
class Components::Pager < Partitia::Ui::Component
  def initialize(list:, action:, noun:)
    @list = list
    @action = action
    @noun = noun
  end

  def view_template
    first = @list.pagy.from
    last = @list.pagy.to
    div(class: "flex flex-wrap items-center justify-between gap-3 border-t border-border px-4 py-3 text-sm text-muted-foreground") do
      p(data: { range: true }) { "#{first}–#{last} of #{@list.total} #{@noun}" }
      return if @list.pages == 1

      Pagination(class: "mx-0 w-auto justify-end") do
        PaginationContent do
          PaginationItem(href: href(@list.page - 1), aria_label: "Previous page", aria_disabled: @list.page == 1 ? "true" : nil,
                         class: (@list.page == 1 ? "pointer-events-none opacity-50" : nil)) { "‹" }
          @list.series.each do |page|
            if page == :gap
              PaginationEllipsis()
            else
              PaginationItem(href: href(page.to_i), active: page.is_a?(String)) { page.to_s }
            end
          end
          PaginationItem(href: href(@list.page + 1), aria_label: "Next page", aria_disabled: @list.page == @list.pages ? "true" : nil,
                         class: (@list.page == @list.pages ? "pointer-events-none opacity-50" : nil)) { "›" }
        end
      end
    end
  end

  private

  def href(page) = "#{@action}?#{@list.to_query(page: page.clamp(1, @list.pages))}"
end
