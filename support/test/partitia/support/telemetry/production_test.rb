require "test_helper"

# The production pass (cnfs-0cd8): resource attributes, the trace id for logs and errors, and
# production's refusals, each through Partitia::Support::Telemetry::Config
class Partitia::Support::Telemetry::ProductionTest < ActiveSupport::TestCase
  Config = Partitia::Support::Telemetry::Config
  Telemetry = Partitia::Support::Telemetry
  OTEL = (%w[OTEL_SERVICE_NAME OTEL_RESOURCE_ATTRIBUTES OTEL_SDK_DISABLED] + Config::OTEL_EXPORTER_ENV).to_h { |k| [ k, nil ] }

  def clean(extra = {}, &) = with_env(OTEL.merge(extra), &)

  def production(extra = {}, sdk = true, &)
    clean({ "SECRET_KEY_BASE_DUMMY" => nil }.merge(extra)) do
      Telemetry.stub(:sdk_configured?, sdk) { yield }
    end
  end

  def verify = Config.verify_production!("production")

  # resource attributes

  test "service.version and deployment.environment.name, from the config" do
    clean("PARTITIA_TELEMETRY_SERVICE_VERSION" => "1.4.2", "PARTITIA_TELEMETRY_DEPLOYMENT_ENVIRONMENT" => "staging") do
      assert_equal({ "service.version" => "1.4.2", "deployment.environment.name" => "staging" }, Config.sdk_resource_attributes)
    end
  end

  test "deployment.environment.name is Rails.env by default; no service.version unless set" do
    rails = Module.new
    rails.define_singleton_method(:env) { "production" }
    stub_const("Rails", rails)

    clean { assert_equal({ "deployment.environment.name" => "production" }, Config.sdk_resource_attributes) }
  end

  test "OTEL_RESOURCE_ATTRIBUTES wins" do
    clean("PARTITIA_TELEMETRY_SERVICE_VERSION" => "1", "PARTITIA_TELEMETRY_DEPLOYMENT_ENVIRONMENT" => "x",
          "OTEL_RESOURCE_ATTRIBUTES" => "service.version=9,deployment.environment.name=prod") do
      assert_empty Config.sdk_resource_attributes
    end
  end

  test "jobs and HTTP are traced by default, ActiveRecord not" do
    clean do
      assert_same true, Config.jobs_tracing
      assert_same true, Config.http_tracing
      assert_same false, Config.db_tracing
    end
    clean("PARTITIA_TELEMETRY_JOBS_TRACING" => "0", "PARTITIA_TELEMETRY_DB_TRACING" => "true") do
      assert_same false, Config.jobs_tracing
      assert_same true, Config.db_tracing
    end
  end

  # production's refusals

  test "production refuses the localhost default exporter once the app exports" do
    production do
      error = assert_raises(Partitia::Support::Config::ProductionError) { verify }
      assert_match(/otlp_endpoint is the localhost default/, error.message)
    end
  end

  test "production takes an endpoint of its own, an OTEL_* exporter, or no SDK at all" do
    production("PARTITIA_TELEMETRY_OTLP_ENDPOINT" => "https://otel.example.com") { assert verify }
    production("OTEL_EXPORTER_OTLP_ENDPOINT" => "https://otel.example.com") { assert verify }
    production("OTEL_TRACES_EXPORTER" => "none") { assert verify }
    production({}, false) { assert verify }
  end

  test "the boot checks are skipped outside production and while assets precompile" do
    production { assert_nil Config.verify_production!("development") }
    production("SECRET_KEY_BASE_DUMMY" => "1") { assert_nil verify }
  end

  test "production refuses sentry-rails without an error DSN" do
    stub_const("Sentry", Module.new)

    production("PARTITIA_TELEMETRY_OTLP_ENDPOINT" => "https://otel.example.com") do
      error = assert_raises(Partitia::Support::Config::ProductionError) { verify }
      assert_match(/error_dsn is not set/, error.message)
    end
    production("PARTITIA_TELEMETRY_OTLP_ENDPOINT" => "https://otel.example.com",
               "PARTITIA_TELEMETRY_ERROR_DSN" => "https://k@glitchtip.example.com/1") { assert verify }
  end

  # the trace id

  test "the installer's Sentry before_send tags an error with the trace id it happened in" do
    OtelSpanCapture.configure!
    config = Struct.new(:before_send).new
    eval(File.read(File.expand_path("../../../../lib/generators/partitia/support/telemetry/templates/sentry_trace_id.rb", __dir__))) # rubocop:disable Security/Eval
    event = Struct.new(:tags).new({})

    assert_same event, config.before_send.call(event, nil)
    assert_empty event.tags

    OtelSpanCapture.with_active_span do |span|
      config.before_send.call(event, nil)

      assert_equal({ otel_trace_id: span.context.hex_trace_id }, event.tags)
    end
  end

  test "trace_id and the log tag: the current trace's id, nothing outside one" do
    OtelSpanCapture.configure!

    assert_nil Telemetry.trace_id
    assert_nil Telemetry::LOG_TAG.call(nil)

    OtelSpanCapture.with_active_span do |span|
      assert_equal span.context.hex_trace_id, Telemetry.trace_id
      assert_equal "trace=#{span.context.hex_trace_id}", Telemetry::LOG_TAG.call(nil)
    end
  end
end
