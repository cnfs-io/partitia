  # Spans beyond the request: a span per job, in the trace of the request that enqueued it
  # (jobs_tracing, default true); a span per outgoing Net::HTTP request (http_tracing, default
  # true); ActiveRecord's model operations (db_tracing, default false).
  # Partitia::Support::Telemetry::Config; PARTITIA_TELEMETRY_JOBS_TRACING=false etc.
  if Partitia::Support::Telemetry::Config.jobs_tracing
    require "opentelemetry/instrumentation/active_job"
    c.use "OpenTelemetry::Instrumentation::ActiveJob", propagation_style: :child
  end
  if Partitia::Support::Telemetry::Config.http_tracing
    require "opentelemetry/instrumentation/net/http"
    c.use "OpenTelemetry::Instrumentation::Net::HTTP"
  end
  if Partitia::Support::Telemetry::Config.db_tracing
    require "opentelemetry/instrumentation/active_record"
    c.use "OpenTelemetry::Instrumentation::ActiveRecord"
  end
