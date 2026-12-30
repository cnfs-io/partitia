# The one status language (ruby-ui skill, rule 4): each of anfs's states to a tone, each tone to
# a Badge variant and an icon, never colour alone (the word is always there). Every page calls it:
#
#   render Components::Status.new(:item, item.state, blocked: item.blocked, progress: item.progress)
#   render Components::Status.new(:space, space.status)
#   render Components::Status.new(:question, question.state)
class Components::Status < Components::Base
  # tone => [Badge variant, text class]
  TONES = {
    neutral: [ :outline, "text-muted-foreground" ],
    info: [ :primary, "text-foreground" ],
    active: [ :warning, "text-warning" ],
    success: [ :success, "text-success" ],
    danger: [ :destructive, "text-destructive" ],
    muted: [ :outline, "text-muted-foreground" ]
  }.freeze

  # kind => state => [tone, icon, label]
  STATES = {
    item: {
      "draft" => [ :neutral, "circle-dashed", "Draft" ],
      "ready" => [ :info, "circle", "Ready" ],
      "active" => [ :active, "circle-half", "Active" ],
      "blocked" => [ :danger, "circle-minus", "Blocked" ],
      "done" => [ :success, "circle-check", "Done" ],
      "dropped" => [ :muted, "circle-x", "Dropped" ]
    },
    space: {
      "ok" => [ :success, "circle-check", "OK" ],
      "partial" => [ :active, "circle-half", "Partial" ],
      "not installed" => [ :muted, "circle-dashed", "Not installed" ],
      "missing" => [ :danger, "circle-minus", "Missing" ]
    },
    question: {
      "open" => [ :active, "help-circle", "Open" ],
      "discuss" => [ :info, "message", "Discuss" ],
      "answered" => [ :success, "circle-check", "Answered" ],
      "withdrawn" => [ :muted, "circle-x", "Withdrawn" ]
    }
  }.freeze

  # kind: :item, :space or :question; style: :badge (a Badge) or :inline (icon and word, for tables)
  def initialize(kind, state, blocked: false, progress: nil, style: :inline)
    @kind = kind
    @state = state.to_s
    # An open item's progress (git's: active) and blocked say more than its state
    @state = "blocked" if kind == :item && blocked && %w[draft ready].include?(@state)
    @state = "active" if kind == :item && progress == "active" && %w[draft ready].include?(@state)
    @style = style
  end

  def view_template
    tone, icon, label = STATES.dig(@kind, @state) || [ :neutral, "circle", @state.humanize.presence || "—" ]
    variant, text = TONES.fetch(tone)
    if @style == :badge
      Badge(variant:, size: :md, class: "gap-1.5", data: { status: @state }) do
        render Components::Icon.new(icon, class: "size-3.5")
        span { label }
      end
    else
      span(class: [ "inline-flex items-center gap-1.5 whitespace-nowrap text-sm", text ], data: { status: @state }) do
        render Components::Icon.new(icon, class: "size-4")
        span(class: (tone == :neutral || tone == :muted ? "text-muted-foreground" : "text-foreground")) { label }
      end
    end
  end
end
