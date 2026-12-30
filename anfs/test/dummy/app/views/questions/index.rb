# The questions asked of the person in a space (dsm question): open ones first (tabs for the other
# states), each with its item, its prompt, its options and a link to answer it on the item's page
class Views::Questions::Index < Views::Page
  STATES = { "open" => "Open", "discuss" => "Discuss", "answered" => "Answered", "withdrawn" => "Withdrawn" }.freeze

  def initialize(place:, questions:, state:, writable:, missing: nil)
    @place = place
    @questions = questions
    @state = state
    @writable = writable
    @missing = missing
  end

  def page_title = "Questions"

  def view_template
    header("Questions", place: @place, crumbs: [ [ "Questions", nil ] ],
           description: "What agents asked the person about #{@place.space}'s items; each is answered on its item's page.")
    return render(Components::StoreMissing.new(space: @place.space, message: @missing)) if @missing

    tabs
    if @questions.empty?
      render Components::EmptyState.new(title: "No #{@state} questions", description: @state == "open" ? "Nothing is waiting for your answer." : nil,
                                        icon: "help-circle")
    else
      div(class: "space-y-3") { @questions.group_by(&:record_id).each { |item, qs| group(item, qs) } }
    end
  end

  private

  def tabs
    nav(class: "mb-5 inline-flex flex-wrap gap-1 rounded-lg bg-muted p-1 text-sm", aria_label: "Question states") do
      STATES.each do |key, label|
        active = key == @state
        a(href: key == "open" ? @place.path("questions") : "#{@place.path('questions')}?state=#{key}",
          aria_current: (active ? "page" : nil),
          class: [ "rounded-md px-3 py-1.5 font-medium transition-colors",
                   active ? "bg-background text-foreground shadow-sm" : "text-muted-foreground hover:text-foreground" ]) { label }
      end
    end
  end

  def group(item, questions)
    first = questions.first
    Card(data: { question_item: item }) do
      CardHeader(class: "flex flex-row flex-wrap items-center gap-x-3 gap-y-1 space-y-0 border-b border-border px-4 py-3") do
        a(href: @place.path("items", item), class: "font-mono text-xs font-semibold hover:underline") { item }
        a(href: @place.path("items", item), class: "min-w-0 flex-1 truncate text-sm font-medium hover:underline", title: first.title) { first.title }
        status(:item, first.item_state) if first.item_state
      end
      ul(class: "divide-y divide-border") do
        questions.each do |q|
          li(class: "flex flex-col gap-2 px-4 py-3 sm:flex-row sm:items-start", data: { question: "#{item}/#{q.id}" }) do
            div(class: "flex items-center gap-2 sm:w-28 sm:shrink-0") do
              span(class: "font-mono text-xs font-semibold") { q.id }
              Badge(variant: :outline, size: :sm) { q.kind }
            end
            div(class: "min-w-0 flex-1 space-y-1.5") do
              p(class: "text-sm") { q.prompt }
              if Array(q.options).any?
                div(class: "flex flex-wrap gap-1") { Array(q.options).each { |option| span(class: "rounded-md border border-border px-1.5 py-0.5 text-xs text-muted-foreground") { option } } }
              end
              p(class: "text-xs text-muted-foreground") { "Answer: #{Array(q.value).join(', ')}" } if q.answered?
            end
            div(class: "flex shrink-0 items-center gap-3 text-xs text-muted-foreground") do
              span { ago(q.asked_at) }
              Link(href: "#{@place.path('items', item)}#q-#{q.id}", variant: :outline, size: :sm) { q.answered? ? "View" : "Answer" }
            end
          end
        end
      end
    end
  end
end
