require "json"
require "pathname"
require "set"
require "active_support/core_ext/string/inflections"

module Partitia
  # Partitia::Support is defined in support.rb; this file holds the engine contract.
  module Support
    # Seed sets, read through the engine contract (each engine's paths["db/seed_schema.yml"])
    autoload :Seeds, "partitia/support/seeds"

    # The engine contract in code (ARCHITECTURE §3): every engine of the family, partitia's
    # and any other's (appwork's), includes it in its engine class.
    #
    #   class Engine < ::Rails::Engine
    #     isolate_namespace Appwork::Crm
    #     include Partitia::Support::Engine
    #   end
    #
    # Including it is all the registration there is: support finds the engines by walking
    # Rails::Engine's subclasses for the ones that include this module, and reads each one's
    # Rails `paths` for its migrations (paths["db/migrate"], tenanted's
    # paths["db/global_migrate"]), published factories (paths["factories"], which the contract
    # declares as lib/<family>/<engine>/factories: lib ships in the gem), seed schema
    # (paths["db/seed_schema.yml"], Partitia::Support::Seeds) and seeds (paths["db/seeds.rb"]). The engine's top-level module is its family (Partitia, Appwork):
    # log tags and telemetry follow it (Partitia::Support.component_namespaces).
    #
    # After boot the contract is closed (Partitia::Support.freeze!, from support's railtie): an
    # engine that includes it later, or declares migration scopes later, raises.
    module Engine
      def self.included(base)
        unless defined?(::Rails::Engine) && base.is_a?(Class) && base < ::Rails::Engine
          raise ArgumentError, "#{base} includes Partitia::Support::Engine but is not a Rails::Engine"
        end

        Partitia::Support.ensure_open!("#{base} includes Partitia::Support::Engine")
        base.extend(ClassMethods)
        declare_factories(base)
      end

      # paths["factories"]: lib/<family>/<engine>/factories (Appwork::Crm::Engine:
      # lib/appwork/crm/factories), where the gem ships them and a host's FactoryBot finds them
      # (Partitia::Support.factory_paths). An engine that keeps them elsewhere sets its own.
      def self.declare_factories(base)
        return if base.name.nil? || base.config.paths["factories"]

        base.config.paths.add "factories", with: "lib/#{base.name.deconstantize.underscore}/factories"
      end

      module ClassMethods
        # The migration scopes the app's databases take their migrations from, as
        # scope => Rails paths key (a folder relative to each engine's root). One engine
        # declares them (partitia-tenanted: tenant and global); with none,
        # Partitia::Support::DEFAULT_MIGRATION_SCOPES (one database, primary).
        #
        #   migration_scopes tenant: "db/migrate", global: "db/global_migrate"
        def migration_scopes(**scopes)
          Partitia::Support.ensure_open!("#{self}.migration_scopes")
          @partitia_migration_scopes = scopes.to_h { |scope, key| [ scope.to_sym, key.to_s ] }.freeze
        end

        def declared_migration_scopes = @partitia_migration_scopes || {}
      end
    end

    # The scope collected when no engine declares its own: one database, db/migrate.
    DEFAULT_MIGRATION_SCOPES = { primary: "db/migrate" }.freeze

    # The engine contract is closed (after boot): see Engine.
    class RegistryFrozen < StandardError; end

    # A database.yml asks for a migration scope no engine declares.
    class UnknownMigrationScope < KeyError; end

    # A database's migrations_paths misses an engine's migrations (the after_initialize check).
    class MigrationsPathsIncomplete < StandardError; end

    class << self
      # The engines that include Partitia::Support::Engine, by name. Live until boot ends,
      # then the snapshot freeze! took.
      def engines
        return @engines if @engines
        return [] unless defined?(::Rails::Engine)

        ::Rails::Engine.descendants.select { |engine| engine.include?(Engine) && engine.name }.sort_by(&:name)
      end

      # Yields Rails (the host app, when there is one) first, so its paths come first in any
      # ordered collection, then every engine.
      def each_engine(&block)
        return enum_for(:each_engine) unless block

        yield ::Rails if defined?(::Rails.root) && ::Rails.root
        engines.each(&block)
      end

      # The families whose engines are tagged by their second segment: Partitia's, and the
      # top-level module of every engine (Appwork's, when an appwork engine is loaded).
      def component_namespaces
        return @component_namespaces if @component_namespaces

        Set["Partitia"].merge(engines.map { |engine| engine.name.split("::").first })
      end

      # The scope => Rails paths key map in effect: the engines' declared scopes, or the
      # default. Two engines declaring a scope with different folders is an ArgumentError.
      def migration_scopes
        declared = engines.each_with_object({}) do |engine, scopes|
          engine.declared_migration_scopes.each do |scope, key|
            if scopes[scope] && scopes[scope] != key
              raise ArgumentError, "migration scope #{scope.inspect} is #{scopes[scope].inspect} and #{key.inspect} (#{engine})"
            end

            scopes[scope] = key
          end
        end
        (declared.empty? ? DEFAULT_MIGRATION_SCOPES : declared).dup.freeze
      end

      # scope => the absolute migration folders that exist: the host's first, then each
      # engine's, read from its Rails paths. A scope no engine declares raises
      # UnknownMigrationScope (never nil: a nil migrations_paths would make Rails fall back to
      # db/migrate and drop every engine's migrations without a word).
      def migrations_paths
        return @migrations_paths if @migrations_paths

        collected = Hash.new do |_, scope|
          raise UnknownMigrationScope, "no migration scope #{scope.inspect}; the app has #{collected.keys.map(&:inspect).join(', ')}"
        end
        migration_scopes.each do |scope, key|
          collected[scope] = each_engine.flat_map { |owner| existent_paths(owner, key) }.uniq.freeze
        end
        collected.freeze
      end

      # database.yml's value for a scope, as YAML (a JSON array):
      #
      #   migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:tenant) %>
      def migrations_paths_yaml(scope) = JSON.generate(migrations_paths[scope.to_sym])

      # Every engine's published factory folders (paths["factories"]), for
      # FactoryBot.definition_file_paths; with engines given, theirs alone.
      def factory_paths(*only) = (only.empty? ? engines : only).flat_map { |engine| existent_paths(engine, "factories") }

      # Every engine's seeds file (paths["db/seeds.rb"]) that exists.
      def seed_files(*only) = (only.empty? ? engines : only).flat_map { |engine| existent_paths(engine, "db/seeds.rb") }

      # The absolute folders (or files) of an owner's Rails paths key that exist: its
      # paths[key] when declared, else the conventional folder under its root. The owner is
      # an engine, or Rails (the host app).
      def existent_paths(owner, key)
        paths = rails_paths(owner)
        found = paths && paths[key]
        return found.existent.map { |path| File.expand_path(path) } if found

        path = Pathname.new(owner.root.to_s).join(key)
        path.exist? ? [ path.to_s ] : []
      end

      # The check support's railtie runs after boot: every database whose migrations_paths
      # reads a scope's folders has all of them, and a database named after a scope (primary,
      # tenant, global) that sets none has nothing an engine would add. Returns the problems
      # (empty when the configs are complete); `configs` are ActiveRecord DatabaseConfigs.
      def migrations_paths_problems(configs, root:)
        expected = migrations_paths
        scopes = migration_scopes.keys
        configs.filter_map do |config|
          set = config.migrations_paths && Array(config.migrations_paths).map { |path| File.expand_path(path, root.to_s) }
          if set.nil?
            scope = config.name.to_sym
            next unless scopes.include?(scope)

            missing = expected[scope] - existent_paths(::Rails, migration_scopes[scope])
            next if missing.empty?

            "#{config.env_name}.#{config.name} sets no migrations_paths, so it would not run #{missing.join(', ')}: " \
              "migrations_paths: <%= Partitia::Support.migrations_paths_yaml(#{scope.inspect}) %>"
          else
            scope = scopes.find { |s| expected[s].intersect?(set) }
            next unless scope

            missing = expected[scope] - set
            next if missing.empty?

            "#{config.env_name}.#{config.name} reads the #{scope.inspect} migrations but misses #{missing.join(', ')}"
          end
        end
      end

      # Close the engine contract (support's railtie, after boot): the engines, their
      # families and migration paths are what they are now; a late include raises.
      def freeze!
        @engines = engines.freeze
        @component_namespaces = component_namespaces.freeze
        @migrations_paths = migrations_paths
        @frozen = true
      end

      def frozen? = @frozen || false

      def ensure_open!(what)
        raise RegistryFrozen, "#{what} after boot: the engine contract is closed once the app has initialized" if frozen?
      end

      # Everything support keeps per process back to its start (tests): the engine contract
      # reopened, logging, extensions and event jobs, navigation.
      def reset!
        @engines = @component_namespaces = @migrations_paths = nil
        @frozen = false
        @navigation = nil
        Logging.reset!
        Extensions.reset!
        self
      end

      private

      def rails_paths(owner)
        if owner.equal?(::Rails)
          ::Rails.application&.paths if ::Rails.respond_to?(:application)
        elsif owner.respond_to?(:paths)
          owner.paths
        end
      end
    end
  end
end
