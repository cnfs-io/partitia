require "test_helper"

class Partitia::Anfs::ErrorsTest < ActiveSupport::TestCase
  def raised(result, &call)
    stub_anfs("wsm.space.list" => result)
    error = assert_raises(Partitia::Anfs::Error) { call ? call.call : Partitia::Anfs::Space.all }

    assert_kind_of Anfs::SDK::Error, error.cause, "the SDK's error is the cause"
    error
  end

  test "the API not reached: Unreachable" do
    assert_instance_of Partitia::Anfs::Unreachable, raised(Fake.unreachable("connection refused"))
  end

  test "a write under the read grant, refused by anfs: Refused, its code" do
    error = raised(Fake.error("refused: a write method (list) under the read grant", code: -32_002))

    assert_instance_of Partitia::Anfs::Refused, error
    assert_equal(-32_002, error.code)
  end

  test "a wrong token: Unauthorized" do
    assert_instance_of Partitia::Anfs::Unauthorized, raised(Fake.error("bad token", code: -32_001))
  end

  test "a verb this anfs does not open: VerbUnavailable" do
    assert_instance_of Partitia::Anfs::VerbUnavailable, raised(Fake.error("no method", code: -32_601))
  end

  test "params the verb does not take, or used wrongly: InvalidRequest" do
    assert_instance_of Partitia::Anfs::InvalidRequest, raised(Fake.error("bad params", code: -32_602))
    assert_instance_of Partitia::Anfs::InvalidRequest, raised(Fake.failed("usage", exit: 64))
  end

  test "busy: Busy" do
    assert_instance_of Partitia::Anfs::Busy, raised(Fake.error("running", code: -32_003))
  end

  test "a person at a terminal: NeedsTerminal, the command to run" do
    error = raised(Fake.failed("needs a terminal", exit: 77, command: %w[wsm list]))

    assert_instance_of Partitia::Anfs::NeedsTerminal, error
    assert_equal %w[wsm list], error.command
    assert_equal 77, error.exit_code
  end

  test "the tool failing: CallFailed, its exit and command" do
    error = raised(Fake.failed("broken", exit: 3, command: %w[wsm list]))

    assert_instance_of Partitia::Anfs::CallFailed, error
    assert_equal 3, error.exit_code
    assert_equal %w[wsm list], error.command
  end

  test "an anfs of another line: Incompatible" do
    Partitia::Anfs.transport = Fake.new({ "wsm.space.list" => [] }, version: "0.49.0")
    error = assert_raises(Partitia::Anfs::Incompatible) { Partitia::Anfs::Space.all }

    assert_match(/needs anfs 0\.52\.x; this anfs is 0\.49\.0/, error.message)
  end

  test "the SDK's timeout: Timeout, an Unreachable" do
    error = Partitia::Anfs::Errors.translated(Anfs::SDK::Timeout.new("no response in 15 s"))

    assert_instance_of Partitia::Anfs::Timeout, error
    assert_kind_of Partitia::Anfs::Unreachable, error
  end

  test "other errors pass through untouched" do
    assert_raises(ZeroDivisionError) { Partitia::Anfs::Errors.translate { 1 / 0 } }
  end
end
