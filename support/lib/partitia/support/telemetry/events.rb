require "opentelemetry"
require_relative "../redaction_config"

module Partitia
  module Support
    module Telemetry
      # Rails.event's events as OpenTelemetry span events (support D8): `crm.deal.won` on the
      # span it happened in (the request's, a job's, a partitia_* span), its payload as the
      # event's attributes (redacted, flattened: "user.name") and the context's tenant and
      # principal (Partitia::Support::EventContext) as `tenant` and `principal`. With no
      # recording span (a console, a job OTel does not trace) the event is a span of its own,
      # under a tracer named after its engine ("crm"), so it is still seen.
      module Events
        CONTEXT_ATTRIBUTES = %i[tenant principal].freeze
        VALUE_TYPES = [ String, Integer, Float, TrueClass, FalseClass ].freeze

        class << self
          def subscribe!
            return if @subscriber

            @subscriber = Subscriber.new
            reporter.subscribe(@subscriber)
          end

          def unsubscribe!
            reporter.unsubscribe(@subscriber) if @subscriber
            @subscriber = nil
          end

          def emit(event)
            name = event[:name].to_s
            attributes = attributes_for(event)
            span = OpenTelemetry::Trace.current_span
            if span.recording?
              span.add_event(name, attributes: attributes)
            else
              tracer(name).in_span(name, attributes: attributes) { }
            end
          end

          def attributes_for(event)
            payload = event[:payload]
            payload = payload.respond_to?(:to_h) ? payload.to_h : {}
            context = (event[:context] || {}).to_h.slice(*CONTEXT_ATTRIBUTES)
            flatten(Partitia::Support::RedactionConfig.redact(payload)).merge(flatten(context))
          end

          private

          def reporter
            require "active_support"
            ActiveSupport.event_reporter
          end

          def tracer(name) = OpenTelemetry.tracer_provider.tracer(name.split(".").first)

          # Keys "a.b" for nested hashes; values OTel takes (symbols as strings), else left out
          def flatten(hash, prefix = nil)
            hash.each_with_object({}) do |(key, value), out|
              path = prefix ? "#{prefix}.#{key}" : key.to_s
              if value.is_a?(Hash)
                out.merge!(flatten(value, path))
              elsif (value = attribute(value)) != nil
                out[path] = value
              end
            end
          end

          def attribute(value)
            case value
            when Symbol then value.to_s
            when *VALUE_TYPES then value
            when Array
              values = value.map { |v| attribute(v) }
              values if values.none?(&:nil?) && values.map(&:class).uniq.size <= 1
            end
          end
        end

        # The reporter's subscriber: an instance, as EventReporter#unsubscribe matches with ===
        class Subscriber
          def emit(event) = Events.emit(event)
        end
      end
    end
  end
end
