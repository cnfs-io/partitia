require "partitia/support"

module Partitia
  module Tenanted
    class Engine < ::Rails::Engine
      include Partitia::Support::Engine

      # The migration scopes a multi-tenant app's databases read, in place of
      # partitia-support's default ({ primary: "db/migrate" }), each a Rails paths key of
      # every engine (and the app):
      #   :tenant -> db/migrate         (every tenant database, the platform's included)
      #   :global -> db/global_migrate  (the shared Tenant registry)
      paths.add "db/global_migrate"
      migration_scopes tenant: "db/migrate", global: "db/global_migrate"

      # Ensure each engine's models that are not explicit subclasses of GlobalRecord
      # are subtenant classes. to_prepare, not after_initialize: a code reload in
      # development gives the engines fresh ApplicationRecord classes, which would
      # otherwise lose the wiring and query the global database (cognito's callback
      # then fails on partitia_iam_identity_links).
      config.to_prepare do
        Partitia::Support.engines.each do |engine|
          next unless defined?(engine.module_parent::ApplicationRecord)

          ar = engine.module_parent::ApplicationRecord
          ar.subtenant_of("ApplicationRecord") if ar.respond_to?(:subtenant_of)
        end
      end

      # Select the tenant's database at the Rack layer, before any controller.
      #
      # activerecord-tenanted auto-inserts its TenantSelector middleware (whenever
      # connection_class is set). By default it resolves a tenant by RAW SUBDOMAIN;
      # our databases are keyed by the opaque, immutable HANDLE (ADR 0002 §5), so
      # the middleware gets Partitia::Tenanted.request_handle: the app's resolver
      # (subdomain by default), then the Tenant lookup to its handle. A blank or
      # unknown name is nil: the request runs untenanted and the TenantResolution
      # concern owns the not-found seam for the app's own routes.
      #
      # At the Rack layer because mounted engines don't inherit the host's
      # ApplicationController: cognito's OIDC callback (/auth/callback) has to run
      # in the tenant's database for the sign-in to land there (D6). The concern's
      # with_tenant on the same handle is then a no-op.
      initializer "partitia_tenanted.rack_tenant_selection" do |app|
        app.config.active_record_tenanted.tenant_resolver = ->(request) { Partitia::Tenanted.request_handle(request) }
      end

      # With partitia-cognito: no sign-in where no database was selected (an
      # unknown tenant, the apex). Registered once, after every gem has loaded;
      # cognito is optional (ARCHITECTURE §2), so only behind defined?.
      config.after_initialize do
        if defined?(Partitia::Cognito)
          Partitia::Cognito.before_sign_in << Partitia::Tenanted::SIGN_IN_NEEDS_DATABASE
        end
      end

      # Make the rake-task helper available when tasks load.
      rake_tasks do
        require "partitia/tenanted/migration_status"
      end

      # Contribute tenant-aware Pry console helpers, but only when a console
      # session starts (never in web/job processes) and only if partitia-dev is
      # present to host them. See Partitia::Tenanted::PryConsole.
      console do
        require "partitia/tenanted/pry_console"
        Partitia::Tenanted::PryConsole.install!
      end
    end
  end
end
