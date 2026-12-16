require "test_helper"

# Log↔trace bridge (plan 03). Proves that, opted in, an emitted log line is
# mirrored as a span event on the currently-active recording span — reached only
# through a runtime `defined?(OpenTelemetry)` probe, so `partitia-support` keeps zero
# load-time OTel coupling. This is the UNIT harness: it stands up a real SDK span
# via OtelSpanCapture rather than pulling partitia-telemetry into this suite.
class Partitia::Support::LoggingBridgeTest < ActiveSupport::TestCase
  setup do
    @backend = LoggerSpy.new
    stub_const("Partitia::Iam::Token", Class.new { include Partitia::Support::Logging })
    Partitia::Support::Logging.backend = @backend
    Partitia::Support::Logging.levels[:default] = :debug
  end

  # 1 — flag OFF (default): no span events even with a recording span active.
  test "adds no span event when bridging is off, even inside a recording span" do
    OtelSpanCapture.with_active_span do
      Partitia::Iam::Token.logger.info("minted")
    end

    assert_empty OtelSpanCapture.last_span_events
    assert_equal [ "[partitia_iam] minted" ], @backend.messages(:info)
  end

  # 2 — flag ON, recording span attached: line becomes a span event carrying the
  # log.severity + log.tag attributes.
  test "mirrors a passing line as a span event with severity and tag attributes" do
    Partitia::Support::Logging.bridge_to_spans = true

    OtelSpanCapture.with_active_span do
      Partitia::Iam::Token.logger.info("minted")
    end

    event = event_named(OtelSpanCapture.last_span_events, "minted")

    assert event, "no span event named minted"
    assert_equal "info", event.attributes["log.severity"]
    assert_equal "partitia_iam", event.attributes["log.tag"]
    # Still mirrored to the backend — bridging does not divert.
    assert_equal [ "[partitia_iam] minted" ], @backend.messages(:info)
  end

  # 3 — flag ON, OpenTelemetry undefined (OTel-absent host): logging still works,
  # no raise. Proves the `defined?` guard is a true probe, not a mere span check.
  test "does not raise when OpenTelemetry is not loaded" do
    Partitia::Support::Logging.bridge_to_spans = true
    hide_const("OpenTelemetry")

    Partitia::Iam::Token.logger.info("minted")

    assert_equal [ "[partitia_iam] minted" ], @backend.messages(:info)
  end

  # 4 — flag ON, OpenTelemetry defined but no active recording span (common case:
  # logging outside any instrument block): no event, no raise.
  test "is silent when no recording span is on the context" do
    Partitia::Support::Logging.bridge_to_spans = true

    Partitia::Iam::Token.logger.info("minted")

    assert_empty OtelSpanCapture.captured_spans
    assert_equal [ "[partitia_iam] minted" ], @backend.messages(:info)
  end

  # 5 — flag ON, line rides a span opened by a DIFFERENT component: log.tag still
  # reads the line's own component, preserving its identity.
  test "keeps the line's own tag when riding a span from another component" do
    Partitia::Support::Logging.bridge_to_spans = true

    OtelSpanCapture.with_active_span("partitia_okf") do
      Partitia::Iam::Token.logger.warn("suspicious")
    end

    event = event_named(OtelSpanCapture.last_span_events, "suspicious")

    assert_equal "partitia_iam", event.attributes["log.tag"]
  end

  # 6 — level filter gates the bridge too: a line below threshold is neither
  # logged nor bridged, and the block is never evaluated.
  test "does not bridge a line below the tag's level threshold" do
    Partitia::Support::Logging.bridge_to_spans = true
    Partitia::Support::Logging.levels["partitia_iam"] = :warn
    evaluated = false

    OtelSpanCapture.with_active_span do
      Partitia::Iam::Token.logger.debug { evaluated = true; "noise" }
    end

    refute evaluated
    assert_empty OtelSpanCapture.last_span_events
    assert_empty @backend.messages(:debug)
  end

  private

  def event_named(events, name)
    events.find { |e| e.name == name }
  end
end
