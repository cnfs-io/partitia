# One of Home's panels, the rows its Turbo Frame takes: the items waiting on the person, the open
# questions, the latest reports (at most limit, then "N more"); what failed when anfs did not
# answer or the space has no store
class Views::Home::Panel < Views::Page
  include Phlex::Rails::Helpers::TurboFrameTag

  EMPTY = {
    "waiting" => [ "Nothing waits on you", "No open item here needs the person." ],
    "questions" => [ "No open questions", "Questions agents ask you appear here." ],
    "reports" => [ "No reports yet", "The report routines write reports into the docs store." ]
  }.freeze

  def initialize(panel:, place:, records:, limit:, error: nil)
    @panel = panel
    @place = place
    @records = records
    @limit = limit
    @error = error
  end

  def view_template
    turbo_frame_tag("panel-#{@panel}") do
      if @error
        failed
      elsif @records.empty?
        empty
      else
        ul(class: "divide-y divide-border", data: { rows: @records.size }) do
          @records.first(@limit).each { row(it) }
          more if @records.size > @limit
        end
      end
    end
  end

  private

  def row(record)
    li do
      a(href: href(record), target: "_top", class: "flex items-center gap-3 px-4 py-2.5 text-sm hover:bg-accent/50") do
        case @panel
        when "waiting"
          span(class: "hidden w-24 shrink-0 font-mono text-xs text-muted-foreground sm:inline") { record.id }
          span(class: "min-w-0 flex-1 truncate") { record.title }
          span(class: "shrink-0 text-xs text-muted-foreground") { ago(record.created_at) }
        when "questions"
          span(class: "hidden w-28 shrink-0 font-mono text-xs text-muted-foreground sm:inline") { "#{record.record_id} #{record.id}" }
          span(class: "min-w-0 flex-1 truncate") { record.prompt }
          span(class: "shrink-0 text-xs text-muted-foreground") { ago(record.asked_at) }
        else
          icon("reports", class: "size-4 text-muted-foreground")
          span(class: "min-w-0 flex-1 truncate") { record.title.presence || record.path }
          span(class: "shrink-0 text-xs text-muted-foreground") { ago(record.day) }
        end
        icon("chevron-right", class: "size-4 text-muted-foreground/60")
      end
    end
  end

  def href(record)
    case @panel
    when "waiting" then @place.path("items", record.id)
    when "questions" then @place.path("items", record.record_id)
    else @place.path("reports", *record.path.split("/"))
    end
  end

  def more
    li do
      all = @panel == "waiting" ? @place.path("items") + "?needs%5B%5D=person" : @place.path(@panel)
      a(href: all, target: "_top", class: "flex items-center justify-between px-4 py-2.5 text-sm text-muted-foreground hover:bg-accent/50") do
        span { "#{@records.size - @limit} more" }
        icon("chevron-right", class: "size-4 text-muted-foreground/60")
      end
    end
  end

  def empty
    title, description = EMPTY.fetch(@panel)
    div(class: "flex items-center gap-3 px-4 py-6 text-sm", data: { empty: @panel }) do
      span(class: "inline-flex size-8 items-center justify-center rounded-lg bg-muted text-muted-foreground") { icon("check") }
      div do
        p(class: "font-medium") { title }
        p(class: "text-muted-foreground") { description }
      end
    end
  end

  def failed
    unreachable = @error.is_a?(Anfs::SDK::ConnectionError)
    div(class: "flex items-start gap-3 px-4 py-6 text-sm", data: { failed: @panel }) do
      span(class: "inline-flex size-8 shrink-0 items-center justify-center rounded-lg bg-destructive/10 text-destructive") do
        icon(unreachable ? "unplug" : "alert")
      end
      div(class: "min-w-0") do
        p(class: "font-medium") { unreachable ? "anfs is not answering" : "This space has no docs store anfs can read" }
        p(class: "truncate text-muted-foreground", title: @error.message) { @error.message }
      end
    end
  end
end
