module Partitia
  module Ui
    # The base of partitia-ui's components, and of any engine's that builds on
    # partitia-ui (appwork's): Phlex, the host's RubyUI kit (Button(...), Card(...)),
    # and the Rails helpers the components use. Independent of the host's
    # Components::Base, so the app's own base class can change freely.
    #
    # Keep logic out of components (ADR 0008): they get what they show from the
    # controller, which got it from a service or a query object.
    class Component < Phlex::HTML
      include RubyUI
      include Phlex::Rails::Helpers::Routes
      include Phlex::Rails::Helpers::Flash
      include Phlex::Rails::Helpers::T
      include Phlex::Rails::Helpers::ContentFor
      include Phlex::Rails::Helpers::FormAuthenticityToken
      include Phlex::Rails::Helpers::DOMID

      private

      # The Rails view context: what navigation items' path and visible_if lambdas, and
      # the Partitia::Ui seams, are given.
      def view = view_context

      def request = view_context.request

      # A form that works with or without Turbo: the authenticity token, and the HTTP
      # method Rails reads from _method for anything but GET and POST.
      def form_for_action(action:, method: :post, **attrs, &block)
        verb = method.to_s.downcase
        form(action: action, method: verb == "get" ? "get" : "post", **attrs) do
          input(type: "hidden", name: "_method", value: verb, autocomplete: "off") unless %w[get post].include?(verb)
          input(type: "hidden", name: view_context.request_forgery_protection_token.to_s, value: form_authenticity_token, autocomplete: "off") unless verb == "get"
          yield if block
        end
      end
    end
  end
end
