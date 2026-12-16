require "test_helper"
require "stringio"

class Partitia::Telemetry::SdkWarningTest < ActiveSupport::TestCase
  setup do
    Partitia::Telemetry.reset_sdk_warning!
    @io = StringIO.new
    @logger = Logger.new(@io)
  end

  teardown { Partitia::Telemetry.reset_sdk_warning! }

  test "when the SDK was never configured, logs one line naming the generator, once per process" do
    Partitia::Telemetry.stub(:sdk_configured?, false) do
      assert_same true, Partitia::Telemetry.warn_if_sdk_unconfigured!(@logger)
      assert_same false, Partitia::Telemetry.warn_if_sdk_unconfigured!(@logger)
    end

    lines = @io.string.lines

    assert_equal 1, lines.size
    assert_includes lines.first, "spans go nowhere"
    assert_includes lines.first, "partitia:telemetry:install"
  end

  test "when the SDK was never configured, tags the line partitia_telemetry through partitia-support's logging by default" do
    Partitia::Telemetry.stub(:sdk_configured?, false) do
      Partitia::Support::Logging.stub(:backend, @logger) do
        Partitia::Telemetry.warn_if_sdk_unconfigured!
      end
    end

    assert_includes @io.string, "[partitia_telemetry]"
  end

  test "says nothing once the SDK is configured" do
    OtelCapture.configure!

    assert_same true, Partitia::Telemetry.sdk_configured?
    assert_same false, Partitia::Telemetry.warn_if_sdk_unconfigured!(@logger)
    assert_empty @io.string
  end
end
