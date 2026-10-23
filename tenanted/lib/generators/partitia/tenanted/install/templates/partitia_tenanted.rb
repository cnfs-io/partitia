# partitia-tenanted configuration.
#
# Tenant resolution strategy. The default reads the request subdomain
# (excluding "www"). Swap in another strategy or tune the exclusions here:
#
#   Partitia::Tenanted.tenant_resolver =
#     Partitia::Tenanted::Resolvers::Subdomain.new(excluded: %w[www admin api])
#   Partitia::Tenanted.tenant_resolver =
#     Partitia::Tenanted::Resolvers::HostHash.new("acme.com" => "acme")
#   Partitia::Tenanted.tenant_resolver =
#     Partitia::Tenanted::Resolvers::Header.new(header: "X-Tenant-Id", trusted: true)

# What to do when a subdomain resolves but no Tenant matches it. By default we
# redirect to the "unknown workspace" page (/tenant-unknown), carrying the
# attempted name in flash so the page can show it. The page is plain HTML; to
# make it your own (point people at your signup flow), add
# app/views/partitia/tenanted/tenant_unknown.html.erb (rendered without a layout;
# locals: title, message, link, name).
#
# Runs in controller context, so redirect_to / render are available. To go back
# to a plain 404, set this to nil. To handle it per-controller instead, leave
# this nil and define #tenant_not_found(name) in ApplicationController.
Partitia::Tenanted.tenant_not_found_handler = ->(tenant_name) do
  flash[:unknown_tenant] = tenant_name
  redirect_to tenant_unknown_path
end

# Who may use the platform console (partitia-ui's tenant registry, when the app
# installs partitia-ui). Runs in controller context as a before_action. Unset, it DENIES every request
# (403), so the registry is closed until you decide who gets in, e.g.:
#
#   Partitia::Tenanted.platform_console_guard = -> do
#     head :forbidden unless current_user&.platform_admin?
#   end
#
# With partitia-iam and partitia-cognito, see the identity wiring in the
# partitia-tenanted README.
