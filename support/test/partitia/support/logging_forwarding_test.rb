require "test_helper"
require "logger"
require "stringio"

# `logger` on every model and controller is a TaggedLogger: callers that take it for a
# Logger (add, level, silence, tagged, formatter, <<) get one.
class Partitia::Support::LoggingForwardingTest < ActiveSupport::TestCase
  module Okf
    class Thing
      include Partitia::Support::Logging
    end
  end

  setup do
    @io = StringIO.new
    @backend = ::Logger.new(@io)
    @backend.formatter = ->(severity, _time, _progname, message) { "#{severity} #{message}\n" }
    Partitia::Support::Logging.backend = @backend
    @logger = Okf::Thing.logger
  end

  test "add and log: tagged, filtered by the tag's level, the progname or block as the message" do
    @logger.add(::Logger::INFO, "hello")
    @logger.log(::Logger::WARN) { "from a block" }
    @logger.add(::Logger::ERROR, nil, "progname as message")
    @logger.add(::Logger::DEBUG, "hidden") # below the :info floor

    assert_equal "INFO [partitia_support] hello\nWARN [partitia_support] from a block\n" \
                 "ERROR [partitia_support] progname as message\n", @io.string
  end

  test "add: UNKNOWN always passes" do
    Partitia::Support::Logging.levels[:default] = :fatal
    @logger.add(::Logger::UNKNOWN, "always")

    assert_includes @io.string, "ANY [partitia_support] always"
  end

  test "level: the stricter of the tag's floor and the backend's; setting it sets the tag's" do
    assert_equal ::Logger::DEBUG, @backend.level
    assert_equal ::Logger::INFO, @logger.level

    @logger.level = ::Logger::DEBUG

    assert_equal :debug, Partitia::Support::Logging.levels["partitia_support"]
    assert_equal ::Logger::DEBUG, @logger.level
    assert_equal ::Logger::DEBUG, @backend.level # the shared backend is not changed

    @backend.level = ::Logger::WARN

    assert_equal ::Logger::WARN, @logger.level
    assert_raises(ArgumentError) { @logger.level = :loud }
  end

  test "forwards silence, formatter, << and the rest to the backend" do
    silenced = Class.new(::Logger) { include ActiveSupport::LoggerSilence }.new(@io)
    silenced.formatter = @backend.formatter
    Partitia::Support::Logging.backend = silenced

    @logger.silence(::Logger::ERROR) { @logger.info("not shown") }
    @logger << "raw\n"

    assert_equal "raw\n", @io.string
    assert_same silenced.formatter, @logger.formatter
    assert_respond_to @logger, :silence
    assert_raises(NoMethodError) { @logger.no_such_method }
  end

  test "forwards tagged to a tagged backend" do
    tagged = ActiveSupport::TaggedLogging.new(::Logger.new(@io))
    Partitia::Support::Logging.backend = tagged

    @logger.tagged("req-1") { tagged.info("inside") }

    assert_includes @io.string, "[req-1] inside"
  end
end
