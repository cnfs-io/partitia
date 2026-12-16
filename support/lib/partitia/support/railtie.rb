module Partitia
  module Support
    class Railtie < ::Rails::Railtie
      # partitia:seed[path]: a seed set (Partitia::Support::Seeds)
      rake_tasks do
        load File.expand_path("tasks/seed.rake", __dir__)
      end

      initializer :set_source_paths do
        Partitia::Support.each_engine { |engine| Partitia::Support.set_source_paths_from(engine) }
      end

      # The engine contract (Partitia::Support::Engine) closes once the app has initialized:
      # first every database that reads the engines' migrations is checked to read all of
      # them (a missing folder fails the boot in development and test, and is logged in
      # production), then the engines, families and migration paths are frozen.
      config.after_initialize do |app|
        Partitia::Support::Railtie.check_migrations_paths(app)
        Partitia::Support.freeze!
      end

      # Production: every config's required_in_production keys and production checks
      # (Partitia::Support::Config), after the app's initializers (where pins are set).
      config.after_initialize do
        Partitia::Support::Config.production_verified.each(&:verify_production!)
      end

      # Production: say at boot when rate limits (partitia_rate_limit) can't hold
      # because the controllers' cache store is a null or memory store.
      config.after_initialize do
        next unless Partitia::Support.production_boot_checks?

        ActiveSupport.on_load(:action_controller_base) do
          Partitia::Support::RateLimit.warn_unless_shared_store(cache_store, Rails.logger)
        end
      end

      # Host extensions of engine models (Extensions, support D9). Every registration is
      # resolved once the app has initialized (after every other to_prepare block, and after
      # eager loading in production) and again after each reload, from a to_prepare block
      # registered then, so it runs last; then registration closes.
      config.after_initialize do |app|
        Partitia::Support::Extensions.verify!
        Partitia::Support::Extensions.freeze!
        Partitia::Support::EventJobs.freeze!
        app.reloader.to_prepare { Partitia::Support::Extensions.verify! }
      end

      # Make `logger` + `instrument` universally available across the whole
      # application — every registered gem AND the host app — so no class ever
      # needs a manual include to log or instrument. This is the entire point of
      # partitia-support owning these: DRYness and consistency, application-wide.
      #
      # Two base classes, two concern sets:
      #   ApplicationRecord     <- Logging + Instrumentable  (logger + instrument)
      #   ApplicationController  <- Logging                   (logger only)
      #
      # Controllers get Logging but NOT instrument: Rails already instruments
      # controller actions natively (process_action.action_controller), and OTel's
      # Rails instrumentation covers request tracing, so auto-mixing `instrument`
      # onto every controller would be redundant surface and risk double-tracing.
      # Logging on controllers, by contrast, is plainly useful and has no native
      # equivalent under the CNFS tag scheme.
      #
      # Both run in `to_prepare` (not `after_initialize`) so the includes survive
      # dev code reloads, which redefine the ApplicationRecord/ApplicationController
      # constants. `include` is idempotent (guarded by `include?`), so re-running is
      # safe and a class that still includes a concern by hand keeps working.
      #
      # Mirrors the plugin walk partitia-tenanted uses for subtenant_of
      # (partitia/tenanted/engine.rb), extended to also reach the host's top-level
      # ApplicationRecord/ApplicationController — the host is not one of
      # Partitia::Support.engines, so it is injected by name.
      config.to_prepare do
        Partitia::Support::Railtie.inject_model_functionality
        Partitia::Support::Railtie.inject_controller_logging
      end

      class << self
        # Partitia::Support.migrations_paths_problems over the app's database configs for
        # this environment: raises in development and test, logs in production. While an app is
        # being made (PARTITIA_SUPPORT_INSTALLING set: cnfs new's template, until the installers
        # have wired database.yml) it logs too: the installers boot the app they wire.
        def check_migrations_paths(app)
          return unless defined?(::ActiveRecord::Railtie) && app.paths["config/database"].existent.any?

          # Read from database.yml without loading ActiveRecord::Base
          require "active_record/database_configurations"
          configs = ::ActiveRecord::DatabaseConfigurations.new(app.config.database_configuration)
                                                         .configs_for(env_name: ::Rails.env, include_hidden: true)
          problems = Partitia::Support.migrations_paths_problems(configs, root: app.root)
          return if problems.empty?

          message = "database.yml misses engine migrations (Partitia::Support.migrations_paths_yaml):\n  #{problems.join("\n  ")}"
          raise Partitia::Support::MigrationsPathsIncomplete, message unless ::Rails.env.production? || installing?

          ::Rails.logger.error(message)
        end

        def installing? = !ENV["PARTITIA_SUPPORT_INSTALLING"].to_s.strip.empty?

        # Mix Logging + Instrumentable into every plugin's ApplicationRecord and
        # the host's top-level ApplicationRecord. Every model — gem or host — then
        # has `logger` + `instrument` with no per-model include. (These two direct
        # includes ARE what a model needs; there is no bundling meta-concern —
        # this railtie is the single place the pair is applied.)
        def inject_model_functionality
          application_record_classes.each do |ar|
            ar.include(Partitia::Support::Logging) unless ar.include?(Partitia::Support::Logging)
            ar.include(Partitia::Support::Instrumentable) unless ar.include?(Partitia::Support::Instrumentable)
          end
        end

        # Mix Partitia::Support::Logging into every plugin's ApplicationController and the
        # host's top-level ApplicationController. Every controller — gem or host —
        # then has `logger`. This is what lets a gem CONCERN mixed into the host's
        # controller (e.g. Partitia::Iam::Authenticatable) find `logger` present: the method
        # lives on the host ApplicationController it was mixed into. (A concern that
        # wants its OWN gem's log tag, rather than the host controller's, still
        # derives the tag from a fixed constant name — see Partitia::Iam::Authenticatable —
        # because inside the concern `self` is the host controller.)
        def inject_controller_logging
          application_controller_classes.each do |ac|
            ac.include(Partitia::Support::Logging) unless ac.include?(Partitia::Support::Logging)
          end
        end

        private

        # Each plugin's namespaced ApplicationRecord (Partitia::Okf::ApplicationRecord,
        # …) plus the host's top-level ::ApplicationRecord, skipping any that are
        # not defined/loaded yet (Zeitwerk-safe: never force a constant to load).
        def application_record_classes
          base_classes(:ApplicationRecord)
        end

        def application_controller_classes
          base_classes(:ApplicationController)
        end

        # Collect the named base class from every plugin's namespace and from the
        # top level (the host). `defined?` on the fully-qualified path avoids
        # force-autoloading a constant that isn't ready.
        def base_classes(const_name)
          namespaces = Partitia::Support.engines.map(&:module_parent)
          namespaces << Object # top-level host constants (::ApplicationRecord etc.)

          namespaces.filter_map do |ns|
            next unless ns.const_defined?(const_name, false)

            ns.const_get(const_name, false)
          end.uniq
        end
      end
    end
  end
end
