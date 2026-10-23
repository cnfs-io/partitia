module Partitia
  module Tenanted
    # The "unknown workspace" system page (ADR 0008): where a request lands whose
    # subdomain (or other resolved tenant name) matches no registered Tenant.
    # Served on the unknown subdomain itself.
    #
    # The installer's tenant_not_found_handler redirects here. The page is plain
    # HTML from i18n (partitia_tenanted.system.tenant_unknown), with no layout. To
    # make it the app's own (point people at signup, say), place a view at
    # app/views/partitia/tenanted/tenant_unknown.html.erb: it is rendered with
    # layout: false and gets the locals title, message, link and name.
    #
    # The host gets a thin subclass via the install generator, so the route the
    # engine draws resolves in the host namespace:
    #   class TenantNotFoundController < Partitia::Tenanted::TenantNotFoundController; end
    class TenantNotFoundController < ::ApplicationController
      include Partitia::Support::SystemPage

      TEMPLATE = "partitia/tenanted/tenant_unknown".freeze

      # The not-found seam's target: resolving the (unknown) tenant here again
      # would send the request back to this page, a redirect loop.
      skip_around_action :switch_tenant, raise: false

      # The resolved-but-unknown tenant name, from the not-found seam's flash (it
      # survives the redirect), else the request's subdomain for a direct visit.
      def unknown
        name = flash[:unknown_tenant].presence || request.subdomain.presence
        scope = "partitia_tenanted.system.tenant_unknown"
        render_system_page TEMPLATE,
                           status: :not_found,
                           title: I18n.t("#{scope}.title"),
                           message: name ? I18n.t("#{scope}.message", name: name) : I18n.t("#{scope}.message_unnamed"),
                           link: { text: I18n.t("#{scope}.link"), href: "#{request.protocol}#{request.domain}#{request.port_string}/" },
                           name: name
      end
    end
  end
end
