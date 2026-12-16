module Partitia
  module Support
    module Telemetry
      # Installs the span bridge and Rails.event's span events at boot, after the app's
      # initializers (one may change Telemetry.prefixes first). The app's opentelemetry.rb
      # (the installer's) configures the SDK, which turns the otherwise no-op bridge into
      # exported spans; without it, one line says so.
      class Railtie < ::Rails::Railtie
        initializer "partitia_telemetry.install", after: :load_config_initializers do
          Partitia::Support::Telemetry.install! unless Partitia::Support::Telemetry.installed?
        end

        config.after_initialize do
          Partitia::Support::Telemetry.warn_if_sdk_unconfigured!
        end

        # Each request's log lines tagged with its trace id ("trace=<hex>"), after the app's
        # environment set its own tags and before the middleware that reads them is built
        initializer "partitia_telemetry.log_tags", before: :build_middleware_stack do |app|
          tags = Array(app.config.log_tags)
          app.config.log_tags = tags + [ Partitia::Support::Telemetry::LOG_TAG ] unless tags.include?(Partitia::Support::Telemetry::LOG_TAG)
        end

        # `notif!` in partitia-dev's console (console sessions only)
        console do
          Partitia::Support::Telemetry::Console.install!
        end
      end
    end
  end
end
