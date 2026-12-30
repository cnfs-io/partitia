# A space whose docs store anfs cannot read (wsm has none for it, or it is not on this machine):
# the page's empty state, what anfs said (its reason and its next: hint, never its stderr), and where to go instead
class Components::StoreMissing < Partitia::Ui::Component
  def initialize(space:, error:)
    @space = space
    @error = error
  end

  def view_template
    render Components::EmptyState.new(title: "No docs store here",
                                      description: "#{@space} has no docs store anfs can read on this machine (not installed, or its space.yml names none).",
                                      icon: "file-question") do
      pre(class: "max-w-full overflow-x-auto whitespace-pre-wrap rounded-md bg-muted px-3 py-2 text-left font-mono text-xs text-muted-foreground",
          data: { anfs_said: true }) { said }
      Link(href: Place.for_space(@space), variant: :outline, size: :sm) { "Back to #{@space}" }
    end
  end

  private

  def said = [ @error.message, ("next: #{@error.next_command}" if @error.next_command.present?) ].compact.join("\n")
end
