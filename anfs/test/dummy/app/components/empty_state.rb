# An empty list, or a part anfs could not give: what is (not) here and what to do next, on RubyUI's
# Empty
class Components::EmptyState < Components::Base
  def initialize(title:, description: nil, icon: "inbox", tone: :default)
    @title = title
    @description = description
    @icon = icon
    @tone = tone
  end

  def view_template(&actions)
    Empty(class: "rounded-xl border border-dashed border-border bg-card/50 py-12", data: { empty: true }) do
      EmptyHeader do
        EmptyMedia(variant: :icon, class: (@tone == :danger ? "bg-destructive/10 text-destructive" : nil)) do
          render Components::Icon.new(@icon, class: "size-5")
        end
        EmptyTitle { @title }
        EmptyDescription { @description } if @description
      end
      EmptyContent(&actions) if actions
    end
  end
end
