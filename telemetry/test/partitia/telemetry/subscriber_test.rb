require "test_helper"

class Partitia::Telemetry::SubscriberTest < ActiveSupport::TestCase
  # Without an SDK (API-only, zero-cost path)

  test "without an SDK, instrumenting a partitia event does not raise" do
    Partitia::Telemetry.install!

    assert_nothing_raised do
      ActiveSupport::Notifications.instrument("partitia_okf.bundle.create", bundle_id: 1) { :ok }
    end
  end
end

# With a host-wired SDK (proves spans emit)
class Partitia::Telemetry::SubscriberWithSdkTest < ActiveSupport::TestCase
  setup do
    OtelCapture.configure!
    OtelCapture.reset!
    Partitia::Telemetry.install!
  end

  test "translates a partitia event into a span named after the event" do
    ActiveSupport::Notifications.instrument("partitia_okf.bundle.create", bundle_id: 42, path: "/x") do
      :work
    end

    refute_nil span("partitia_okf.bundle.create")
  end

  test "folds payload entries onto the span as namespaced attributes" do
    ActiveSupport::Notifications.instrument("partitia_okf.bundle.create", bundle_id: 42, path: "/x") { }

    attributes = span("partitia_okf.bundle.create").attributes

    assert_equal 42, attributes["partitia_okf.bundle.create.bundle_id"]
    assert_equal "/x", attributes["partitia_okf.bundle.create.path"]
  end

  test "drops payload keys listed in RedactionConfig.sensitive_fields" do
    ActiveSupport::Notifications.instrument(
      "partitia_iam.session.open", principal_id: "p-1", email: "a@b.c", "access_token" => "t", tenant: "acme"
    ) { }

    assert_equal [ "partitia_iam.session.open.tenant" ], span("partitia_iam.session.open").attributes.keys
  end

  test "drops a host's additional sensitive fields too" do
    with_env("PARTITIA_REDACTION_ADDITIONAL_FIELDS" => "ssn") do
      ActiveSupport::Notifications.instrument("partitia_okf.bundle.create", ssn: "123", bundle_id: 1) { }
    end

    attributes = span("partitia_okf.bundle.create").attributes

    refute attributes.key?("partitia_okf.bundle.create.ssn")
    assert_equal 1, attributes["partitia_okf.bundle.create.bundle_id"]
  end

  test "names the tracer after the event's first segment (the underscored module)" do
    ActiveSupport::Notifications.instrument("partitia_okf.bundle.create") { }

    assert_equal "partitia_okf", span("partitia_okf.bundle.create").instrumentation_scope.name
  end

  test "matches an underscored component across the segment boundary" do
    # Guards the prefix matcher: "partitia" must capture "partitia_okf.*" even though an
    # underscore (not a dot) follows the prefix. A naive /\Acnfs(\.|\z)/ misses this.
    ActiveSupport::Notifications.instrument("partitia_iam.session.open") { }

    assert_includes span_names, "partitia_iam.session.open"
  end

  test "nests inner partitia events under the outer span" do
    ActiveSupport::Notifications.instrument("partitia_okf.bundle.create") do
      ActiveSupport::Notifications.instrument("partitia_okf.concept.create") { }
    end

    assert_equal span("partitia_okf.bundle.create").span_id, span("partitia_okf.concept.create").parent_span_id
  end

  test "marks the span errored when the block raises" do
    error = assert_raises(RuntimeError) do
      ActiveSupport::Notifications.instrument("partitia_okf.bundle.create") { raise "boom" }
    end

    assert_equal "boom", error.message
    assert_equal OpenTelemetry::Trace::Status::ERROR, span("partitia_okf.bundle.create").status.code
  end

  test "does not subscribe to non-partitia prefixes" do
    ActiveSupport::Notifications.instrument("process_action.action_controller") { }

    refute_includes span_names, "process_action.action_controller"
  end

  private

  def span(name) = OtelCapture.captured_spans.find { |s| s.name == name }

  def span_names = OtelCapture.captured_spans.map(&:name)
end
