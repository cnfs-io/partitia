require "test_helper"
require "rack"
require "rack/mock"

# rack_tracing: the block the installer writes into the app's
# `OpenTelemetry::SDK.configure` (templates/request_tracing.rb), and the request
# span it produces parenting the partitia_* spans. No collector: the suite's
# in-memory exporter (test/support/otel_sdk.rb).
class Partitia::Support::Telemetry::RequestTracingTest < ActiveSupport::TestCase
  SNIPPET_PATH = File.expand_path("../../../../lib/generators/partitia/support/telemetry/templates/request_tracing.rb", __dir__)

  # The generated SDK configure block

  test "the configure block uses Rack, ActionPack and ActionView by default" do
    assert_equal %w[
      OpenTelemetry::Instrumentation::Rack
      OpenTelemetry::Instrumentation::ActionPack
      OpenTelemetry::Instrumentation::ActionView
    ], instrumentation_used(nil)
  end

  # ActionView's railtie references it in after_initialize; a real app failed to boot without it
  test "the configure block loads OTel's ActiveSupport instrumentation for ActionView's railtie" do
    instrumentation_used(nil)

    assert defined?(OpenTelemetry::Instrumentation::ActiveSupport::Instrumentation)
  end

  test "the configure block uses nothing with PARTITIA_TELEMETRY_RACK_TRACING=false" do
    assert_empty instrumentation_used("false")
  end

  test "the configure block leaves ActiveRecord untraced" do
    assert_empty instrumentation_used(nil).grep(/ActiveRecord/)
  end

  # Spans

  test "with the Rack instrumentation, a request span parents the partitia_* span" do
    start_capture
    require "opentelemetry/instrumentation/rack"
    rack = OpenTelemetry::Instrumentation::Rack::Instrumentation.instance
    rack.install({})
    middleware, *args = rack.middleware_args
    app = Rack::Builder.new.tap { |b| b.use(middleware, *args) }.tap { |b| b.run(engine_app) }.to_app

    spans = get(app, "/auth/login")

    request = spans.find { |s| s.kind == :server }
    engine = spans.find { |s| s.name == "partitia_cognito.sessions_controller.login_start" }

    assert_equal "GET", request.name
    assert_equal request.trace_id, engine.trace_id
    assert_equal request.span_id, engine.parent_span_id
  end

  test "without the Rack instrumentation, there is no request span and the partitia_* span is a root" do
    start_capture

    spans = get(engine_app, "/auth/login")

    assert_equal %w[partitia_cognito.sessions_controller.login_start], spans.map(&:name)
    assert_equal OpenTelemetry::Trace::INVALID_SPAN_ID, spans.first.parent_span_id
  end

  private

  # Evaluates the snippet against a configurator that records each `use`.
  def instrumentation_used(env_value)
    used = []
    c = Object.new
    c.define_singleton_method(:use) { |name, *| used << name }
    with_env("PARTITIA_TELEMETRY_RACK_TRACING" => env_value) do
      eval(File.read(SNIPPET_PATH), binding, SNIPPET_PATH) # rubocop:disable Security/Eval
    end
    used
  end

  def start_capture
    OtelSpanCapture.configure!
    OtelSpanCapture.reset!
    Partitia::Support::Telemetry.install!
  end

  def engine_app
    lambda do |_env|
      ActiveSupport::Notifications.instrument("partitia_cognito.sessions_controller.login_start", provider: "x") { }
      [ 302, { "location" => "/idp" }, [] ]
    end
  end

  def get(app, path)
    Rack::MockRequest.new(app).get(path)
    OtelSpanCapture.captured_spans
  end
end
