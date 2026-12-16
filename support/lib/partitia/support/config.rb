# frozen_string_literal: true

require "anyway_config"
require "active_support/core_ext/module/delegation"

module Partitia
  module Support
    # Base class for config classes across the CNFS gem family (anyway_config
    # convention). A gem defines a subclass per config surface:
    #
    #   module Partitia::Iam
    #     class Config < Partitia::Support::Config
    #       config_name :partitia_iam    # config/partitia_iam.yml, credentials.partitia_iam, ENV["PARTITIA_IAM_*"]
    #       attr_config :issuer, session_ttl: 3600
    #     end
    #   end
    #
    # Each subclass resolves values from, in ascending priority (anyway_config's
    # loader registry, with its Rails overrides):
    #   1. attr_config defaults
    #   2. config/<name>.yml: ERB, then the current environment's section
    #      (<NAME>_CONF=path replaces the path)
    #   3. config/<name>.local.yml: development only (Anyway::Settings.use_local_files),
    #      merged as it is, not by environment (keys are top-level); gitignored
    #   4. Rails credentials[:<name>], then config/credentials/local.yml.enc in
    #      development only — when Rails is present
    #   5. ENV vars prefixed with <NAME>_ (nested keys via double underscore)
    #
    # anyway_config's optional ejson (an `ejson` binary on PATH) and doppler
    # (DOPPLER_TOKEN set) loaders are excluded: they would silently override ENV
    # depending on the machine. EXCLUDED_SOURCES says which; a loader an app adds
    # itself still applies. A subclass (or the app, on this class) can choose its
    # own list with `self.configuration_sources = [...]` (anyway_config >= 2.8).
    #
    # Works pre-boot and without Rails, consistent with partitia-support's charter:
    # anyway_config's Rails integrations (credentials source, config/configs
    # autoloading) activate only when Rails is loaded.
    #
    # Production requirements, one mechanism for every gem (ARCHITECTURE §4: production
    # refuses a missing or development-only setting), all following
    # Partitia::Support.production_boot_checks? (so not during assets:precompile):
    #
    #   required_in_production :issuer, :client_id   # anyway_config's required ..., env: :production
    #   production_check("hmac_key is the public development literal") { hmac_key != LEGACY }
    #
    # support's railtie runs verify_production! on every config that declares either, after
    # the app's initializers: loading the config raises Anyway::Config::ValidationError on a
    # missing key, and a failing check raises ProductionError.
    class Config < Anyway::Config
      EXCLUDED_SOURCES = %i[ejson doppler].freeze

      # A production check failed at boot.
      class ProductionError < Anyway::Config::ValidationError; end

      # The configs that declare production requirements (support's railtie verifies them).
      def self.production_verified = (@production_verified ||= [])

      class << self
        # Keys production must set: anyway_config's `required ..., env: :production`, declared
        # only where production boot checks run (decided when the class loads, by
        # anyway_config's environment: Rails.env, or ANYWAY_ENV without Rails).
        def required_in_production(*names, **nested)
          production_verify!
          return unless Partitia::Support.production_boot_checks?(Anyway::Settings.current_environment)

          required(*names, env: :production, **nested)
        end

        # A production requirement beyond presence: the block runs on the loaded config at
        # boot and passes when truthy; else ProductionError with the message.
        def production_check(message, &check)
          production_verify!
          production_checks << [ message, check ]
        end

        def production_checks = (@production_checks ||= [])

        # Where production boot checks run: load the config (its required_in_production keys)
        # and run its production checks. Returns the config, or nil when skipped.
        def verify_production!(env = Anyway::Settings.current_environment)
          return unless Partitia::Support.production_boot_checks?(env)

          config = instance
          failed = production_checks.reject { |_, check| config.instance_exec(&check) }.map(&:first)
          raise ProductionError, "#{config_name}: #{failed.join('; ')}" if failed.any?

          config
        end

        private

        def production_verify!
          list = Partitia::Support::Config.production_verified
          list << self unless list.include?(self)
        end

        public

        # Singleton instance + delegation so `Partitia::Iam::Config.issuer` works without
        # instantiating everywhere. (Same pattern anyway_config's install
        # generator produces — beware attribute names that shadow Anyway::Config
        # class methods, see palkan/anyway_config#120.)
        #
        # @instance is a class-level ivar, so each subclass memoizes its own.
        def instance
          @instance ||= new
        end

        # Drop the memoized instance (next access re-resolves all sources).
        # Primarily for specs that mutate ENV between examples.
        def reset_instance!
          @instance = nil
        end

        # The loaders this class reads, in anyway_config's order: every registered
        # loader except EXCLUDED_SOURCES, read when a config is built (so loaders
        # the Rails integration adds at boot are included), unless this class or an
        # ancestor below Config set its own list.
        def configuration_sources
          return @configuration_sources if instance_variable_defined?(:@configuration_sources)
          return superclass.configuration_sources if superclass < Partitia::Support::Config

          Anyway.loaders.keys - EXCLUDED_SOURCES
        end

        delegate_missing_to :instance
      end
    end
  end
end
