Partitia::Ui::Engine.routes.draw do
  # The tenant console (ADR 0008: moved from partitia-tenanted, ERB until D9 makes it
  # Phlex): screens over Partitia::Tenanted::Tenant, only when the app has tenancy.
  # The app mounts the engine (partitia:ui:install: /console), so this is
  # /console/tenants.
  resources :tenants if defined?(Partitia::Tenanted)
end
