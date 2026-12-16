    # Each error carries the OpenTelemetry trace id it happened in (the Sentry SDK keeps a
    # trace id of its own, not OpenTelemetry's): search Tempo for it
    config.before_send = lambda do |event, _hint|
      trace_id = Partitia::Support::Telemetry.trace_id
      event.tags[:otel_trace_id] = trace_id if trace_id
      event
    end
