# The base of the app's pages: partitia-ui's View (the page's <title>, its date and muted helpers,
# RubyUI's kit) plus the header every page has (the place's breadcrumbs, a title, a description,
# actions) and the app's shared parts.
class Views::Page < Partitia::Ui::View
  private

  # The breadcrumbs (the organisation, its sub-spaces, then crumbs: [label, path]; the last is the
  # page), a title, a description, actions on the right
  def header(title, place: nil, crumbs: [], description: nil, eyebrow: nil, &actions)
    trail = (place ? place.trail : []) + crumbs
    div(class: "mb-6 space-y-3") do
      breadcrumbs(trail) if trail.size > 1
      div(class: "flex flex-wrap items-end justify-between gap-4") do
        div(class: "min-w-0 space-y-1") do
          p(class: "text-xs font-medium uppercase tracking-wider text-muted-foreground") { eyebrow } if eyebrow
          h1(class: "text-2xl font-semibold tracking-tight text-balance") { title }
          p(class: "max-w-prose text-sm text-muted-foreground") { description } if description
        end
        div(class: "flex flex-wrap items-center gap-2", &actions) if actions
      end
    end
  end

  def breadcrumbs(trail)
    Breadcrumb do
      BreadcrumbList(class: "text-xs sm:text-sm") do
        trail.each_with_index do |(label, path), i|
          BreadcrumbSeparator() if i.positive?
          BreadcrumbItem do
            if i == trail.size - 1 || path.nil?
              BreadcrumbPage(class: "max-w-56 truncate") { label }
            else
              BreadcrumbLink(href: path) { label }
            end
          end
        end
      end
    end
  end

  def icon(name, **) = render(Components::Icon.new(name, **))

  def status(kind, state, **) = render(Components::Status.new(kind, state, **))

  # A date as anfs's lists show it: today, N days, else the date (anfs-model's are Strings)
  def ago(date)
    date = ActiveModel::Type::Date.new.cast(date)
    return muted if date.nil?

    days = (Date.current - date.to_date).to_i
    text = if days <= 0 then "today"
    elsif days == 1 then "yesterday"
    elsif days < 30 then "#{days} days"
    elsif date.year == Date.current.year then date.strftime("%b %-d")
    else date.strftime("%b %-d, %Y")
    end
    time(datetime: date.to_date.iso8601, title: date.to_date.iso8601, class: "whitespace-nowrap tabular-nums") { text }
  end

  # The note a write shows under the read grant (its controls disabled)
  def read_only_note(what)
    div(class: "flex items-start gap-2 rounded-lg border border-dashed border-border bg-muted/40 px-3 py-2 text-xs text-muted-foreground",
        data: { read_only: true }) do
      icon("lock", class: "mt-0.5 size-3.5")
      p { plain "#{what} needs the write grant: this app reads anfs with "; code(class: "font-mono") { "grant: read" }; plain "." }
    end
  end
end
