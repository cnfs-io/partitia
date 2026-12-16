require "test_helper"

class Partitia::Support::LoggingTest < ActiveSupport::TestCase
  # Two classes in distinct namespaces, defined once for the tag tests.
  setup do
    stub_const("Okf::Button", Class.new { include Partitia::Support::Logging })
    stub_const("Chorus::Agent", Class.new { include Partitia::Support::Logging })
  end

  test "tags each class with its component (partitia-prefixed, from the first segment)" do
    assert_equal "partitia_okf", Okf::Button.logger.tag
    assert_equal "partitia_chorus", Chorus::Agent.logger.tag
  end

  test "gives instances the same logger as their class" do
    assert_same Okf::Button.logger, Okf::Button.new.logger
  end

  test "falls back to the 'partitia' tag for an anonymous (nameless) class" do
    anon = Class.new { include Partitia::Support::Logging }

    assert_equal "partitia", anon.logger.tag
  end

  test "per-tag levels: emits one tag's debug while suppressing another's when only the first is verbose" do
    backend = use_spy_backend
    Partitia::Support::Logging.levels[:default] = :warn
    Partitia::Support::Logging.levels["partitia_okf"] = :debug

    Okf::Button.logger.debug("built")
    Chorus::Agent.logger.debug("spawned")

    assert_equal [ "[partitia_okf] built" ], backend.messages(:debug)
  end

  test "per-tag levels: emits at or above the tag's configured floor" do
    backend = use_spy_backend
    Partitia::Support::Logging.levels["partitia_okf"] = :warn

    Okf::Button.logger.info("noise")
    Okf::Button.logger.error("boom")

    assert_empty backend.messages(:info)
    assert_equal [ "[partitia_okf] boom" ], backend.messages(:error)
  end

  test "block form: does not evaluate the block when the level is disabled" do
    backend = use_spy_backend
    Partitia::Support::Logging.levels["partitia_okf"] = :info
    evaluated = false

    Okf::Button.logger.debug { evaluated = true }

    refute evaluated
    assert_empty backend.messages(:debug)
  end

  test "block form: evaluates and emits the block when the level is enabled" do
    backend = use_spy_backend
    Partitia::Support::Logging.levels["partitia_okf"] = :debug

    Okf::Button.logger.debug { "computed #{2 + 2}" }

    assert_equal [ "[partitia_okf] computed 4" ], backend.messages(:debug)
  end

  test "backend: returns a stdlib Logger when Rails is undefined (degrade path)" do
    assert_nil defined?(Rails)
    assert_kind_of Logger, Partitia::Support::Logging.backend
  end

  test "backend: defaults to Rails.logger when Rails is present" do
    rails_logger = LoggerSpy.new
    rails = Class.new do
      define_singleton_method(:logger) { rails_logger }
    end
    stub_const("Rails", rails)

    Partitia::Support::Logging.levels[:default] = :info
    Okf::Button.logger.warn("via rails")

    assert_equal [ "[partitia_okf] via rails" ], rails_logger.messages(:warn)
  end

  test "redirects output to a host-assigned backend, tagged and formatted" do
    io = StringIO.new
    Partitia::Support::Logging.backend = Logger.new(io)
    Partitia::Support::Logging.levels[:default] = :info

    Okf::Button.logger.info("hello")

    assert_includes io.string, "[partitia_okf] hello"
  end

  private

  def use_spy_backend
    LoggerSpy.new.tap { |spy| Partitia::Support::Logging.backend = spy }
  end
end
