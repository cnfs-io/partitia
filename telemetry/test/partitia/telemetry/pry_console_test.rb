require "test_helper"

class Partitia::Telemetry::PryConsoleTest < ActiveSupport::TestCase
  PryConsole = Partitia::Telemetry::PryConsole

  # notif! attaches/detaches a real subscriber on the process-global bus; make
  # sure each test starts and ends in the OFF state.
  setup { reset_notif! }
  teardown { reset_notif! }

  test "starts OFF" do
    assert_equal "telemetry notif OFF", PryConsole.notif
  end

  test "notif! toggles ON then OFF, echoing the resulting state each time" do
    assert_equal "telemetry notif ON", PryConsole.notif!
    assert_equal "telemetry notif ON", PryConsole.notif

    assert_equal "telemetry notif OFF", PryConsole.notif!
    assert_equal "telemetry notif OFF", PryConsole.notif
  end

  test "logs partitia events while ON" do
    logged = capture_log do
      PryConsole.notif!
      ActiveSupport::Notifications.instrument("partitia_okf.bundle.create", bundle_id: 9) { :ok }
    end

    assert_includes logged.join, "partitia_okf.bundle.create"
    assert_includes logged.join, "bundle_id"
  end

  test "does not log after being toggled OFF" do
    logged = capture_log do
      PryConsole.notif!   # ON
      PryConsole.notif!   # OFF
      ActiveSupport::Notifications.instrument("partitia_okf.bundle.create") { :ok }
    end

    assert_empty logged
  end

  # .install!

  test "install! is a no-op when partitia-dev is absent" do
    hide_const("Partitia::Dev") do
      assert_nothing_raised { PryConsole.install! }
    end
  end

  test "install! registers a notif! command with partitia-dev's console when present" do
    builder = Struct.new(:commands) { def command(name, &) = commands << name }.new([])
    fake_partitia_dev = Module.new do
      def self.console
        yield(@builder)
      end
    end
    fake_partitia_dev.instance_variable_set(:@builder, builder)

    stub_const("Partitia::Dev", fake_partitia_dev) { PryConsole.install! }

    assert_equal [ :notif! ], builder.commands
  end

  private

  def reset_notif!
    PryConsole.notif! if PryConsole.notif.end_with?("ON")
  end

  def capture_log(&)
    logged = []
    PryConsole.stub(:partitia_telemetry_log, ->(msg) { logged << msg }, &)
    logged
  end
end
