# One document or report (dsm show): its title, type, unit and dates, its body as Markdown, the
# records it names and that name it
class Views::Documents::Show < Views::Page
  def initialize(place:, document:, kind:)
    @place = place
    @document = document
    @kind = kind
  end

  def page_title = @document.title.presence || @document.path

  def view_template
    label = @kind == :reports ? "Reports" : "Documents"
    header(page_title, place: @place, crumbs: [ [ label, @place.path(@kind.to_s) ], [ @document.path.split("/").last, nil ] ],
           description: @document.description) do
      Badge(variant: :outline) { @document.type.to_s }
    end
    div(class: "grid gap-8 lg:grid-cols-[minmax(0,1fr)_16rem]") do
      article(class: "min-w-0", data: { body: true }) { render Components::Markdown.new(@document.body) }
      aside do
        Card do
          CardContent(class: "pt-6") do
            dl(class: "grid grid-cols-[5rem_minmax(0,1fr)] gap-x-3 gap-y-2 text-sm") do
              field("Path") { span(class: "break-all font-mono text-xs") { @document.path } }
              field("Type") { plain @document.type.to_s }
              field("Unit") { plain @document.unit_id } if @document.unit_id
              field("Status") { plain @document.status } if @document.status
              field("Date") { ago(@document.date) } if @document.date
              field("Updated") { ago(@document.updated) } if @document.updated
              field("Items") { ids(@document.item_ids) } if @document.item_ids.any?
            end
          end
        end
      end
    end
  end

  private

  def field(label, &)
    dt(class: "text-muted-foreground") { label }
    dd(class: "min-w-0", &)
  end

  def ids(list) = div(class: "flex flex-wrap gap-1") { list.each { |id| a(href: @place.path("items", id.to_s), class: "font-mono text-xs hover:underline") { id.to_s } } }
end
