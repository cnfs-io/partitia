# What went wrong with anfs, in the shell: not found (404), refused (403), not answering (503: the
# engine's Unreachable), or a failed call (502). Each says what happened and what to try.
class Views::Errors::Show < Views::Page
  KINDS = {
    not_found: [ "file-question", "Not found", "anfs has nothing at this address. It may have been moved, or the space has no such record." ],
    refused: [ "lock", "Not allowed", "This app reads anfs with the read grant; that needs the write grant." ],
    unreachable: [ "unplug", "anfs is not answering", "The app could not reach anfs's toolkit API on this machine. Is anfsd running? (anfs status)" ],
    failed: [ "alert", "anfs could not do that", "The call reached anfs and failed; its message is below." ]
  }.freeze

  def initialize(kind:, message:)
    @kind = kind
    @message = message
  end

  def page_title = KINDS.dig(@kind, 1)

  def view_template
    icon_name, title, description = KINDS.fetch(@kind)
    div(class: "mx-auto max-w-xl py-10", data: { error: @kind.to_s }) do
      render Components::EmptyState.new(title:, description:, icon: icon_name, tone: (@kind == :not_found ? :default : :danger)) do
        pre(class: "max-w-full overflow-x-auto whitespace-pre-wrap rounded-md bg-muted px-3 py-2 text-left font-mono text-xs text-muted-foreground") { @message.to_s }
        div(class: "flex flex-wrap justify-center gap-2") do
          Link(href: request.fullpath, variant: :primary, size: :sm) { "Try again" } if @kind == :unreachable
          Link(href: "/organizations", variant: :outline, size: :sm) { "Organisations" }
        end
      end
    end
  end
end
