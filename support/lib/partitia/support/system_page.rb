require "erb"
require "active_support/core_ext/string/output_safety"

module Partitia
  module Support
    # System pages (ADR 0008 §1): the few pages plumbing must answer itself ("workspace
    # unknown", "sign-in unavailable", the apex 404). Minimal plain HTML from i18n
    # strings the caller passes, with no layout and no CSS framework.
    #
    # The host overrides one by placing its own view at the page's template path
    # (e.g. app/views/partitia/tenanted/tenant_unknown.html.erb). It is rendered with
    # layout: false (the host's view chooses its own markup) and gets the locals
    # `title`, `message` and whatever else the page passes.
    #
    # A controller mixin (render_system_page) over SystemPage.render; both use only
    # the controller API (respond_to, render, template_exists?), so this gem stays
    # free of a Rails dependency.
    module SystemPage
      # The built-in page.
      def self.html(title:, message:, link: nil)
        h = ->(text) { ERB::Util.html_escape(text.to_s) }
        anchor = link && %(\n<p><a href="#{h.call(link[:href])}">#{h.call(link[:text])}</a></p>)
        <<~HTML
          <!DOCTYPE html>
          <html lang="#{h.call(defined?(I18n) ? I18n.locale : 'en')}">
          <head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>#{h.call(title)}</title></head>
          <body>
          <h1>#{h.call(title)}</h1>
          <p>#{h.call(message)}</p>#{anchor}
          </body>
          </html>
        HTML
      end

      # Render `template` from the host when it has one, else the built-in page, in
      # `controller`. HTML for an HTML (or any) client, the message as plain text for
      # the rest. For code that runs in a controller it does not define (a hook
      # instance_exec'd in another engine's controller): SystemPage.render(self, ...).
      def self.render(controller, template, status:, title:, message:, link: nil, **locals)
        controller.respond_to do |format|
          format.html do
            if controller.template_exists?(template)
              controller.render template: template, layout: false, status: status,
                                locals: { title: title, message: message, link: link, **locals }
            else
              controller.render html: html(title: title, message: message, link: link).html_safe, # rubocop:disable Rails/OutputSafety
                                status: status
            end
          end
          format.any { controller.render plain: message, status: status, content_type: "text/plain" }
        end
      end

      private

      def render_system_page(template, **options)
        SystemPage.render(self, template, **options)
      end
    end
  end
end
