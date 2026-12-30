# An item's priority (P0 most urgent): P0 and P1 stand out, the rest are quiet, none is a dash
class Components::Priority < Components::Base
  def initialize(priority) = @priority = priority

  def view_template
    return span(class: "text-muted-foreground") { "—" } if @priority.nil?

    tone = case @priority
    when 0 then "text-destructive font-semibold"
    when 1 then "text-warning font-semibold"
    else "text-muted-foreground"
    end
    span(class: [ "font-mono text-xs tabular-nums", tone ], title: "Priority #{@priority}") { "P#{@priority}" }
  end
end
