# One item (dsm item show): its title, state, kind, unit and priority; what waits on the person; its
# body as Markdown; its questions with their answer forms; its details and its state's controls.
# The forms are disabled under the read grant (the note says why); under write they post (dsm
# answer, dsm item update).
class Views::Items::Show < Views::Page
  def initialize(place:, item:, questions:, writable:)
    @place = place
    @item = item
    @questions = questions
    @writable = writable
  end

  def page_title = "#{@item.id} #{@item.title}"

  def view_template
    header(@item.title, place: @place, crumbs: [ [ "Items", @place.path("items") ], [ @item.id, nil ] ]) do
      status(:item, @item.state, blocked: @item.blocked, progress: @item.progress, style: :badge)
    end
    meta_line
    div(class: "grid gap-8 lg:grid-cols-[minmax(0,1fr)_18rem]") do
      div(class: "min-w-0 space-y-8") do
        needs_person if @item.needs == "person"
        article(data: { body: true }) { render Components::Markdown.new(@item.body) }
        questions if @questions.any?
      end
      aside(class: "space-y-4") do
        details_card
        state_card
      end
    end
  end

  private

  def meta_line
    div(class: "-mt-3 mb-6 flex flex-wrap items-center gap-x-3 gap-y-1 text-sm text-muted-foreground") do
      span(class: "font-mono text-xs") { [ @item.id, @item.name ].compact.join(" ") }
      dot
      span { @item.kind }
      if @item.unit_id
        dot
        span(class: "inline-flex items-center gap-1") { icon("layers", class: "size-3.5"); plain @item.unit_id }
      end
      if @item.priority
        dot
        render Components::Priority.new(@item.priority)
      end
      if @item.tags.present?
        dot
        @item.tags.each { |tag| Badge(variant: :outline, size: :sm) { tag } }
      end
    end
  end

  def dot = span(class: "text-muted-foreground/50", aria_hidden: "true") { "·" }

  def needs_person
    Alert(variant: :warning, class: "border-warning/40 bg-warning/5", data: { needs_person: true }) do
      icon("inbox")
      AlertTitle { "Waiting on you" }
      AlertDescription(class: "text-foreground/90") do
        step = @item.needs_line.to_s.sub(/\A\*\*Needs the person:\*\*\s*/, "").presence
        step ? render(Components::Markdown.new(step, strip_title: false, compact: true)) : plain("The next step is the person's.")
      end
    end
  end

  def questions
    section(aria_labelledby: "questions", data: { questions: @questions.size }) do
      h2(id: "questions", class: "mb-3 text-lg font-semibold") { "Questions" }
      div(class: "space-y-4") { @questions.each { question(it) } }
    end
  end

  def question(q)
    Card(id: "q-#{q.id}", data: { question: q.id }) do
      CardHeader(class: "space-y-2 pb-3") do
        div(class: "flex flex-wrap items-center gap-2 text-xs text-muted-foreground") do
          span(class: "font-mono font-semibold text-foreground") { q.id }
          status(:question, q.state, style: :badge)
          span { q.kind }
          span { "round #{q.round}" } if q.round
          span { "asked by #{q.asked_by}" } if q.asked_by
        end
        CardTitle(class: "text-base font-medium leading-snug") { q.prompt }
      end
      CardContent do
        if q.answered?
          answered(q)
        elsif q.open? || q.discuss?
          answer_form(q)
        end
      end
    end
  end

  def answered(q)
    div(class: "rounded-lg bg-muted/50 px-3 py-2 text-sm") do
      p do
        span(class: "text-muted-foreground") { "Answer: " }
        strong { Array(q.value).join(", ").presence || "—" }
      end
      p(class: "mt-1 text-muted-foreground") { q.note } if q.note.present?
      p(class: "mt-1 text-xs text-muted-foreground") { [ q.answered_by, q.answered_at && I18n.l(q.answered_at.to_date, format: :long) ].compact.join(", ") }
    end
  end

  def answer_form(q)
    form_for_action(action: @place.path("items", @item.id, "questions", q.id, "answer"), class: "space-y-3") do
      fieldset(disabled: !@writable, class: "space-y-3 disabled:opacity-60") do
        legend(class: "sr-only") { "Answer #{q.id}" }
        choices(q)
        Input(type: "text", name: "note", placeholder: "A note (optional)", aria_label: "Note")
        div(class: "flex items-center gap-2") do
          Button(type: :submit, size: :sm) { "Answer" }
        end
      end
      read_only_note("Answering") unless @writable
    end
  end

  def choices(q)
    case q.kind
    when "bool"
      div(class: "flex gap-2") do
        [ [ "true", "Yes" ], [ "false", "No" ] ].each { |value, text| choice("radio", "value", value, text) }
      end
    when "select"
      div(class: "space-y-1.5") { Array(q.options).each { choice("radio", "value", it, it) } }
    when "multi"
      div(class: "space-y-1.5") { Array(q.options).each { choice("checkbox", "value[]", it, it) } }
    else
      Textarea(name: "value", rows: 3, placeholder: "Your answer", aria_label: "Answer")
    end
  end

  def choice(type, name, value, text)
    label(class: "flex cursor-pointer items-start gap-2 rounded-lg border border-border px-3 py-2 text-sm has-[:checked]:border-primary has-[:checked]:bg-accent") do
      input(type:, name:, value:, class: "mt-0.5 size-4 shrink-0 accent-primary")
      span { text }
    end
  end

  def details_card
    Card do
      CardHeader(class: "pb-2") { CardTitle(class: "text-sm font-semibold") { "Details" } }
      CardContent do
        dl(class: "grid grid-cols-[6rem_minmax(0,1fr)] gap-x-3 gap-y-2 text-sm") do
          field("State") { status(:item, @item.state, blocked: @item.blocked, progress: @item.progress) }
          field("Kind") { plain @item.kind.to_s }
          field("Unit") { @item.unit_id ? a(href: "#{@place.path('items')}?unit%5B%5D=#{CGI.escape(@item.unit_id)}", class: "hover:underline") { @item.unit_id } : muted }
          field("Priority") { render Components::Priority.new(@item.priority) }
          field("Created") { ago(@item.created_at) }
          field("Updated") { ago(@item.updated) } if @item.updated
          field("Closed") { ago(@item.closed_at) } if @item.closed_at
          field("Depth") { plain @item.depth.to_i.zero? ? "0, can start" : @item.depth.to_s } unless @item.depth.nil?
          links("Blocked by", @item.blocked_by_ids)
          list("Branches", @item.branches)
          list("Commits", @item.commits)
        end
      end
    end
  end

  def field(label, &)
    dt(class: "text-muted-foreground") { label }
    dd(class: "min-w-0 break-words", &)
  end

  def links(label, ids)
    return if ids.blank?

    field(label) do
      div(class: "flex flex-wrap gap-1") do
        Array(ids).each { |id| a(href: @place.path("items", id.to_s), class: "font-mono text-xs hover:underline") { id.to_s } }
      end
    end
  end

  def list(label, values)
    return if values.blank?

    field(label) { div(class: "space-y-0.5") { Array(values).each { |value| div(class: "truncate font-mono text-xs", title: value.to_s) { value.to_s } } } }
  end

  # dsm item update: draft, ready, done, dropped (the write grant)
  def state_card
    Card(data: { state_controls: true }) do
      CardHeader(class: "pb-2") { CardTitle(class: "text-sm font-semibold") { "State" } }
      CardContent(class: "space-y-3") do
        form_for_action(action: @place.path("items", @item.id, "state")) do
          fieldset(disabled: !@writable, class: "grid grid-cols-2 gap-2 disabled:opacity-60") do
            legend(class: "sr-only") { "Set the state" }
            Records::ITEM_STATES.each do |state|
              Button(type: :submit, name: "state", value: state, size: :sm,
                     variant: (state == @item.state ? :secondary : :outline), aria_pressed: (state == @item.state).to_s) { state.capitalize }
            end
          end
        end
        read_only_note("Changing the state") unless @writable
      end
    end
  end
end
