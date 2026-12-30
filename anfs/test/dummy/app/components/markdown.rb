# Markdown (an item's or a document's body) as HTML, by commonmarker (GitHub's flavour: tables,
# task lists, strikethrough, autolinks). Raw HTML in the source is not passed through (commonmarker's
# default, render.unsafe false), so a record's body cannot inject markup. Styled by Tailwind's
# typography plugin (prose), its colours the tokens' (application.css).
class Components::Markdown < Components::Base
  OPTIONS = {
    extension: { table: true, strikethrough: true, autolink: true, tasklist: true, footnotes: true },
    render: { unsafe: false, github_pre_lang: true, hardbreaks: false },
    parse: { smart: false }
  }.freeze

  # strip_title: the body's leading "# Title" left out (the page shows the title itself);
  # compact: small type, no outer margins (a line in an alert)
  def initialize(text, strip_title: true, compact: false)
    @compact = compact
    @text = text.to_s
    @text = @text.sub(/\A\s*# [^\n]*\n+/, "") if strip_title
  end

  def view_template
    size = @compact ? "prose-sm text-inherit [&>:first-child]:mt-0 [&>:last-child]:mb-0" : "prose-sm sm:prose-base"
    div(class: [ "prose prose-anfs max-w-none", size ], data: { markdown: true }) do
      raw safe(Commonmarker.to_html(@text, options: OPTIONS, plugins: { syntax_highlighter: nil }))
    end
  end
end
