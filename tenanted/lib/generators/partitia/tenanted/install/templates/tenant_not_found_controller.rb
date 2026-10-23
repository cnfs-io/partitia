# Landing page for an unknown workspace (a subdomain with no matching Tenant).
# Behavior lives in the engine; this thin subclass exists so routes resolve in
# the host namespace and so you can customize by overriding #unknown (call
# super or replace). To change only the page, add
# app/views/partitia/tenanted/tenant_unknown.html.erb.
class TenantNotFoundController < Partitia::Tenanted::TenantNotFoundController
end
