require "test_helper"

# Rails.event -> span events (support D8), on the SDK's in-memory exporter
class Partitia::Support::Telemetry::EventsTest < ActiveSupport::TestCase
  setup do
    OtelSpanCapture.configure!
    Partitia::Support::Telemetry.install!
  end

  teardown { ActiveSupport.event_reporter.clear_context }

  def reporter = ActiveSupport.event_reporter

  test "an event is a span event on the current span, with the context's tenant and principal" do
    reporter.set_context(tenant: "acme", principal: "urn:p:1", request_id: "r1")

    ActiveSupport::Notifications.instrument("partitia_crm.request.handle") do
      reporter.notify("crm.deal.won", id: 7, stage: :won)
    end

    span = OtelSpanCapture.captured_spans.find { |s| s.name == "partitia_crm.request.handle" }
    event = span.events.find { |e| e.name == "crm.deal.won" }

    assert_equal({ "id" => 7, "stage" => "won", "tenant" => "acme", "principal" => "urn:p:1" }, event.attributes)
  end

  test "with no recording span, an event is a span of its own, traced under its engine" do
    reporter.notify("crm.deal.won", id: 7)

    span = OtelSpanCapture.captured_spans.find { |s| s.name == "crm.deal.won" }

    assert_equal "crm", span.instrumentation_scope.name
    assert_equal({ "id" => 7 }, span.attributes)
  end

  test "redacts the payload, nested values included, and flattens it" do
    reporter.notify("crm.contact.created", id: 1, contact: { email: "a@b.c", name: "Ada" }, tags: %w[a b], thing: Object.new)

    span = OtelSpanCapture.captured_spans.find { |s| s.name == "crm.contact.created" }

    assert_equal({ "id" => 1, "contact.name" => "Ada", "tags" => %w[a b] }, span.attributes)
  end

  test "uninstall! stops it" do
    Partitia::Support::Telemetry.uninstall!

    reporter.notify("crm.deal.won", id: 7)

    assert_empty(OtelSpanCapture.captured_spans.select { |s| s.name == "crm.deal.won" })
  end
end
