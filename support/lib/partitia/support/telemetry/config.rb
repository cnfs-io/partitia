require "active_support/core_ext/object/blank"
require_relative "../config"

module Partitia
  module Support
    module Telemetry
      # The app's observability settings (ARCHITECTURE §4, §7, Q2). Resolves, in ascending
      # priority:
      #
      #   config/partitia_telemetry.yml → credentials.partitia_telemetry → PARTITIA_TELEMETRY_*
      #
      # Settings:
      #
      #   service_name   OTel `service.name`. nil (default) derives it from the Rails app's
      #                  module name, underscored (`MyShop::Application` → "my_shop"); see
      #                  #resolved_service_name.
      #   otlp_endpoint  Base URL of the OTLP/HTTP collector (no `/v1/traces`). Defaults to
      #                  pcm's `stack/telemetry` collector.
      #   error_dsn      GlitchTip/Sentry DSN. nil (default) = error reporting off. A secret:
      #                  credentials or PARTITIA_TELEMETRY_ERROR_DSN, never a literal in the app.
      #   prefixes       Event-name prefixes the span bridge subscribes to
      #                  (`PARTITIA_TELEMETRY_PREFIXES=partitia,myapp`).
      #   rack_tracing   Trace the app's requests with OTel's Rack, ActionPack and ActionView
      #                  instrumentation (the generated initializer reads it). Default true;
      #                  `PARTITIA_TELEMETRY_RACK_TRACING=false` (or 0/no) turns it off. The
      #                  partitia_* spans stay on either way.
      #   jobs_tracing   A span per job, in the trace of the request that enqueued it
      #                  (OTel's ActiveJob instrumentation). Default true.
      #   http_tracing   A span per outgoing Net::HTTP request (an IdP, an API). Default true.
      #   db_tracing     ActiveRecord spans (OTel's ActiveRecord instrumentation: model
      #                  operations, not each query). Default false.
      #   service_version            OTel `service.version` (a release, a commit). nil: left out.
      #   deployment_environment     OTel `deployment.environment.name`. nil: Rails.env.
      #
      # Production (Partitia::Support.production_boot_checks?), once the app exports (an SDK is
      # configured): the exporter must not be the localhost default (set otlp_endpoint or an
      # OTEL_EXPORTER_* variable, or OTEL_TRACES_EXPORTER), and with sentry-rails in the app
      # error_dsn must be set. Both are production checks (Partitia::Support::Config), not
      # anyway_config's `required`: an app that exports nothing needs neither.
      #
      # The standard OTEL_* variables still win for the OTel SDK (OTel's own convention): when
      # one is set, the sdk_* readers below return nil and the generated initializer leaves
      # that setting to the SDK.
      class Config < Partitia::Support::Config
        config_name :partitia_telemetry

        DEFAULT_OTLP_ENDPOINT = "http://localhost:4318".freeze
        DEFAULT_PREFIXES = %w[partitia].freeze

        # OTel variables that, when set, mean the SDK picks the exporter/endpoint itself
        # (OTEL_TRACES_EXPORTER=none|console included).
        OTEL_EXPORTER_ENV = %w[
          OTEL_EXPORTER_OTLP_ENDPOINT
          OTEL_EXPORTER_OTLP_TRACES_ENDPOINT
          OTEL_TRACES_EXPORTER
        ].freeze

        attr_config :service_name, :error_dsn, :service_version, :deployment_environment,
                    otlp_endpoint: DEFAULT_OTLP_ENDPOINT,
                    prefixes: DEFAULT_PREFIXES,
                    rack_tracing: true,
                    jobs_tracing: true,
                    http_tracing: true,
                    db_tracing: false

        # ENV values are strings; without this "0" would autocast to 0 (truthy).
        coerce_types rack_tracing: :boolean, jobs_tracing: :boolean, http_tracing: :boolean,
                     db_tracing: :boolean, service_version: :string

        production_check(
          "otlp_endpoint is the localhost default (#{DEFAULT_OTLP_ENDPOINT}): set " \
          "PARTITIA_TELEMETRY_OTLP_ENDPOINT, OTEL_EXPORTER_OTLP_ENDPOINT or OTEL_TRACES_EXPORTER"
        ) { !exports_to_default_endpoint? }

        production_check("error_dsn is not set and sentry-rails is in the app: set PARTITIA_TELEMETRY_ERROR_DSN") do
          !defined?(::Sentry) || error_reporting? || (::Sentry.respond_to?(:initialized?) && ::Sentry.initialized?)
        end

        # service_name, else the Rails app's module name underscored, else nil.
        def resolved_service_name
          name = service_name.to_s.strip
          return name unless name.empty?

          rails_app_name
        end

        # Prefixes as an array of strings (ENV gives a comma list or a single string).
        def prefix_list
          Array(prefixes).flat_map { |p| p.to_s.split(",") }.map(&:strip).reject(&:empty?)
        end

        def error_reporting?
          !error_dsn.to_s.strip.empty?
        end

        # The service.name to hand the SDK, or nil when OTEL_SERVICE_NAME is set (the SDK's
        # resource detection then supplies it).
        def sdk_service_name
          return nil if otel_env?("OTEL_SERVICE_NAME")

          resolved_service_name
        end

        # The full OTLP/HTTP traces URL to hand the exporter, or nil when any OTEL_* exporter
        # variable is set (the SDK then builds the exporter from ENV).
        def sdk_traces_endpoint
          return nil if OTEL_EXPORTER_ENV.any? { |var| otel_env?(var) }

          "#{otlp_endpoint.to_s.chomp("/")}/v1/traces"
        end

        # OTel resource attributes the SDK does not set itself: service.version and
        # deployment.environment.name, less any OTEL_RESOURCE_ATTRIBUTES already names
        def sdk_resource_attributes
          from_env = ENV["OTEL_RESOURCE_ATTRIBUTES"].to_s.split(",").map { |pair| pair.split("=", 2).first.to_s.strip }
          {
            "service.version" => service_version.to_s.strip.presence,
            "deployment.environment.name" => (deployment_environment.to_s.strip.presence || rails_env)
          }.compact.except(*from_env)
        end

        # The app exports spans (an SDK is configured) to the localhost default: the SDK's
        # exporter comes from otlp_endpoint, unchanged, and no OTEL_* variable overrides it
        def exports_to_default_endpoint?
          return false unless Partitia::Support::Telemetry.sdk_configured?
          return false if otel_env?("OTEL_SDK_DISABLED") && ENV["OTEL_SDK_DISABLED"].strip.casecmp?("true")

          !sdk_traces_endpoint.nil? && otlp_endpoint.to_s.chomp("/") == DEFAULT_OTLP_ENDPOINT
        end

        private

        def rails_env
          ::Rails.env.to_s if defined?(::Rails) && ::Rails.respond_to?(:env)
        end

        def otel_env?(var)
          !ENV[var].to_s.strip.empty?
        end

        def rails_app_name
          return nil unless defined?(::Rails) && ::Rails.respond_to?(:application) && ::Rails.application

          ::Rails.application.class.module_parent_name.underscore
        rescue StandardError
          nil
        end
      end
    end
  end
end
