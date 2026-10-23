Rails.application.routes.draw do
  # The "unknown workspace" system page (ADR 0008). Outside the subdomain
  # constraints because the visitor is sitting on the unknown subdomain when the
  # not-found seam redirects them here. The installer's tenant_not_found_handler
  # points at it (tenant_unknown_path / _url).
  #
  # The host owns the root routes on both planes (ADR 0003 §6). The tenant
  # registry's screens (/tenants) are partitia-ui's, mounted only when the app
  # installs it.
  get "tenant-unknown", to: "tenant_not_found#unknown", as: :tenant_unknown
end
