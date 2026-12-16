require "test_helper"

# .set_span_context enriches the currently-active span with attributes, reached
# only through a runtime `defined?(OpenTelemetry)` probe (same charter as the
# log↔trace bridge: zero load-time OTel coupling). Proven here against a real SDK
# span via OtelSpanCapture rather than pulling partitia-telemetry into this suite.
class Partitia::Support::SetSpanContextTest < ActiveSupport::TestCase
  # 1 — attributes land on the active recording span (the tenanted use case:
  # tenant.subdomain / tenant.handle stamped mid-request).
  test "stamps attributes onto the active recording span" do
    OtelSpanCapture.with_active_span do
      Partitia::Support::Instrumentable.set_span_context("tenant.subdomain" => "acme", "tenant.handle" => "h_123")
    end

    assert_equal({ "tenant.subdomain" => "acme", "tenant.handle" => "h_123" },
                 last_span_attributes.slice("tenant.subdomain", "tenant.handle"))
  end

  # 2 — nil values are dropped, not written (handle unknown until after the DB
  # lookup, so callers pass nil freely).
  test "drops nil values rather than writing them" do
    OtelSpanCapture.with_active_span do
      Partitia::Support::Instrumentable.set_span_context("tenant.subdomain" => "acme", "tenant.handle" => nil)
    end

    assert_equal "acme", last_span_attributes["tenant.subdomain"]
    refute last_span_attributes.key?("tenant.handle")
  end

  # 3 — OpenTelemetry undefined (OTel-absent host): no raise. Proves the guard is
  # a true probe, not a mere span check.
  test "does not raise when OpenTelemetry is not loaded" do
    hide_const("OpenTelemetry")

    assert_nil defined?(OpenTelemetry)
    Partitia::Support::Instrumentable.set_span_context(foo: "bar")
  end

  # 4 — OpenTelemetry defined but no recording span on the context (untenanted
  # request / telemetry not installed): silent, no raise, no span created.
  test "is silent when no recording span is on the context" do
    Partitia::Support::Instrumentable.set_span_context(foo: "bar")

    assert_empty OtelSpanCapture.captured_spans
  end

  private

  def last_span_attributes
    OtelSpanCapture.captured_spans.last&.attributes || {}
  end
end
