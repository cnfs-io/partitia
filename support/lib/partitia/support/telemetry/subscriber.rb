require "opentelemetry"
require "opentelemetry/instrumentation/active_support/span_subscriber"
require_relative "../redaction_config"

module Partitia
  module Support
    module Telemetry
      # One family of ActiveSupport::Notifications events (a prefix: "partitia" captures
      # "partitia_okf.bundle.create") as OpenTelemetry spans, through OTel's own ActiveSupport
      # subscriber (opentelemetry-instrumentation-active_support): it opens the span when the
      # block starts and closes it when it ends, so spans inside nest under it, and records an
      # exception. Partitia adds what OTel leaves to a transform:
      #
      # - the span is named after the event, its tracer after the event's first segment
      #   ("partitia_okf"), as Partitia::Support::Logging tags the gem's lines;
      # - attributes are the payload, redacted (Partitia::Support::RedactionConfig.redact: the
      #   app's filter_parameters and the family's names, nested values included) and flattened,
      #   each key prefixed with the event name ("partitia_okf.bundle.create.bundle_id"). Values
      #   OTel does not take (nil, objects) are left out.
      module Subscriber
        ERROR_KEYS = %i[exception exception_object].freeze
        NAME_KEY = :__partitia_telemetry_event

        class << self
          # Subscribe to `prefix`'s events; returns the subscription (to unsubscribe)
          def subscribe(prefix)
            ActiveSupport::Notifications.subscribe(matcher(prefix), SpanSubscriber.new(
              pattern: matcher(prefix), tracer: Tracers, notification_payload_transform: method(:transform)
            ))
          end

          # The payload as span attributes: redacted, flattened, prefixed with the event name
          def transform(payload)
            name = payload[NAME_KEY]
            attributes = payload.reject { |key, _| ERROR_KEYS.include?(key) || key.to_s.start_with?("__") }
            flatten(Partitia::Support::RedactionConfig.redact(attributes), name)
          end

          private

          # The first segment starts with the prefix ("partitia" matches "partitia_okf.")
          def matcher(prefix) = /\A#{Regexp.escape(prefix)}[^.]*(\.|\z)/

          def flatten(hash, prefix)
            hash.each_with_object({}) do |(key, value), out|
              path = "#{prefix}.#{key}"
              value.is_a?(Hash) ? out.merge!(flatten(value, path)) : out[path] = value
            end
          end
        end

        # OTel's subscriber, told the event's name (for the transform's prefix)
        class SpanSubscriber < OpenTelemetry::Instrumentation::ActiveSupport::SpanSubscriber
          def start(name, id, payload)
            payload[NAME_KEY] = name
            super
          end

          def finish(name, id, payload)
            super
          ensure
            payload.delete(NAME_KEY)
          end
        end

        # A tracer per component (the event's first segment), for the one subscriber per prefix
        module Tracers
          def self.start_span(name, **options)
            component = name.to_s.split(".").first
            component = "partitia" if component.nil? || component.empty?
            OpenTelemetry.tracer_provider.tracer(component).start_span(name, **options)
          end
        end
      end
    end
  end
end
