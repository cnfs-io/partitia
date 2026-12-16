require "opentelemetry"
require "active_support/isolated_execution_state"
require "active_support/notifications"

require_relative "logging"
require_relative "redaction_config"
require_relative "telemetry/config"
require_relative "telemetry/subscriber"
require_relative "telemetry/events"
require_relative "telemetry/console"
require_relative "telemetry/railtie" if defined?(Rails::Railtie)

module Partitia
  module Support
    # Telemetry (support D7, once the gem partitia-telemetry): the family's events as
    # OpenTelemetry spans and span events, over `opentelemetry-api` only. The API is a no-op
    # until the app configures an SDK, so this costs nothing in an app that exports nothing.
    # Whether an app exports is the app's choice: `bin/rails g partitia:support:telemetry` adds
    # the SDK, the OTLP exporter, OTel's instrumentation and Sentry/GlitchTip, and the
    # initializers that configure them from Telemetry::Config (PARTITIA_TELEMETRY_*).
    #
    # Two streams (support D8):
    #
    # - ActiveSupport::Notifications (Instrumentable): what has a duration. Each event whose
    #   name starts with a registered prefix ("partitia", "appwork") is a span named after it
    #   (Subscriber: OTel's ActiveSupport subscriber, attributes redacted).
    #
    #       instrument(:create, bundle_id: id) { ... }   # span "partitia_okf.bundle.create"
    #
    # - Rails.event: what happens (`crm.deal.won`). Each is a span event on the current span,
    #   with its payload (redacted) and its context's tenant and principal as attributes
    #   (Events).
    #
    # The railtie installs both at boot, and logs once when no SDK is configured.
    module Telemetry
      SDK_MISSING_MESSAGE =
        "OpenTelemetry SDK is not configured: partitia_* spans go nowhere. " \
        "Run `bin/rails g partitia:support:telemetry` (adds the SDK and " \
        "config/initializers/opentelemetry.rb).".freeze

      # A log tag (config.log_tags) with the request's trace id, so a log line leads to its
      # trace: "trace=<hex>"; nothing outside a trace
      LOG_TAG = ->(_request) { (id = Partitia::Support::Telemetry.trace_id) && "trace=#{id}" }

      class << self
        # The Notifications prefixes the span bridge subscribes to: Config#prefixes
        # (PARTITIA_TELEMETRY_PREFIXES, "partitia" by default), then each registered family
        # (Partitia::Support.component_namespaces: "appwork"). A host may append its own
        # (`Partitia::Support::Telemetry.prefixes << "myapp"`) before install!.
        def prefixes
          @prefixes ||= (Config.prefix_list + Partitia::Support.component_namespaces.map(&:underscore)).uniq
        end

        # Forget the memoized prefixes (specs)
        def reset_prefixes!
          @prefixes = nil
        end

        # True once a real (SDK) tracer provider is registered; the API's default is a
        # ProxyTracerProvider that drops every span until the SDK replaces it
        def sdk_configured?
          !OpenTelemetry.tracer_provider.instance_of?(OpenTelemetry::Internal::ProxyTracerProvider)
        end

        # Log SDK_MISSING_MESSAGE once per process when no SDK was configured (ARCHITECTURE §7:
        # not a silent no-op). Returns true when it logged.
        def warn_if_sdk_unconfigured!(logger = default_logger)
          return false if @sdk_warned || sdk_configured?

          @sdk_warned = true
          logger&.warn(SDK_MISSING_MESSAGE)
          true
        end

        # For specs
        def reset_sdk_warning!
          @sdk_warned = false
        end

        # Subscribe the span bridge to every prefix and Rails.event's events to span events.
        # Idempotent. Returns self.
        def install!
          return self if @installed

          @subscribers = prefixes.map { |prefix| Subscriber.subscribe(prefix) }
          Events.subscribe!
          @installed = true
          self
        end

        # Detach everything install! attached (specs, or a host reconfiguring prefixes)
        def uninstall!
          Array(@subscribers).each { |s| ActiveSupport::Notifications.unsubscribe(s) }
          Events.unsubscribe!
          @subscribers = nil
          @installed = false
          self
        end

        def installed?
          !!@installed
        end

        # The current trace's id (hex), or nil outside a recorded trace: for log tags and error
        # reports (the Sentry SDK keeps a trace id of its own, not OpenTelemetry's)
        def trace_id
          context = OpenTelemetry::Trace.current_span.context
          context.hex_trace_id if context.valid?
        end


        private

        # Tagged `[partitia_telemetry]`, as before the fold
        def default_logger
          Partitia::Support::Logging.build_for("Partitia::Telemetry")
        end
      end
    end
  end
end
