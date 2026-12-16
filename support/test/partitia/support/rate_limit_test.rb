# frozen_string_literal: true

require "test_helper"
require "logger"
require "tmpdir"

class Partitia::Support::RateLimitTest < ActiveSupport::TestCase
  teardown do
    Partitia::Support::RateLimit.reset!
    ENV.delete("PARTITIA_RATE_LIMITS_LIMITS__SIGN_IN__TO")
  end

  test ".fetch returns a registered limit's defaults" do
    Partitia::Support::RateLimit.register(:sign_in, to: 20, within: 60)

    assert_equal({ to: 20, within: 60 }, Partitia::Support::RateLimit.fetch(:sign_in))
  end

  test ".fetch merges the app's override over the registered defaults" do
    Partitia::Support::RateLimit.register(:sign_in, to: 20, within: 60)
    ENV["PARTITIA_RATE_LIMITS_LIMITS__SIGN_IN__TO"] = "5"
    Partitia::Support::RateLimit::Config.reset_instance!

    assert_equal({ to: 5, within: 60 }, Partitia::Support::RateLimit.fetch("sign_in"))
  end

  test "warns when the store can't hold a limit (null or memory store), not for a shared one" do
    require "active_support/cache"
    logger = LoggerSpy.new

    assert_same true, Partitia::Support::RateLimit.warn_unless_shared_store(ActiveSupport::Cache::NullStore.new, logger)
    assert_same true, Partitia::Support::RateLimit.warn_unless_shared_store(ActiveSupport::Cache::MemoryStore.new, logger)
    assert(logger.messages(:warn).any? { |m| m.match?(/rate limits won't hold: .* is MemoryStore/) }, logger.messages(:warn).inspect)
    assert_same false, Partitia::Support::RateLimit.warn_unless_shared_store(ActiveSupport::Cache::FileStore.new(Dir.tmpdir), logger)
  end

  test ".fetch raises on an unknown name" do
    error = assert_raises(Partitia::Support::RateLimit::UnknownLimit) { Partitia::Support::RateLimit.fetch(:nope) }
    assert_match(/unknown rate limit :nope/, error.message)
  end
end

# The controller API the concern uses, recorded: Rails' rate_limit macro (its
# with: callable is run as Rails would, in the controller), controller_path,
# action_name, and SystemPage's respond_to/template_exists?/render. Rails-free,
# like the rest of this suite; cognito's request tests cover the real thing.
class Partitia::Support::RateLimitingTest < ActiveSupport::TestCase
  Format = Struct.new(:client) do
    def html
      yield if client == :html
    end

    def any
      yield unless client == :html
    end
  end

  setup do
    Partitia::Support::RateLimit.register(:widgets, to: 2, within: 60)
    format = Format
    @controller_class = Class.new do
      class << self
        attr_reader :rate_limits

        def name = "Partitia::Widgets::ThingsController"

        def rate_limit(**options)
          (@rate_limits ||= []) << options
        end
      end

      include Partitia::Support::RateLimiting
      partitia_rate_limit :widgets, only: :limited

      attr_accessor :client
      attr_reader :rendered

      def controller_path = "partitia/widgets/things"
      def action_name = "limited"
      define_method(:respond_to) { |&block| block.call(format.new(client || :html)) }
      def template_exists?(_name) = false

      def render(**options)
        @rendered = options
      end

      def over_limit
        instance_exec(&self.class.rate_limits.last[:with])
        rendered
      end
    end
  end

  teardown { Partitia::Support::RateLimit.reset! }

  test "wraps Rails' rate_limit with the named limit, passing only:/except: through" do
    options = @controller_class.rate_limits.first

    assert_equal({ to: 2, within: 60.seconds, name: "widgets", only: :limited }, options.slice(:to, :within, :name, :only))
    refute options.key?(:except)
  end

  test "answers a 429 system page past the limit, and emits rate_limited" do
    events = []
    subscriber = ActiveSupport::Notifications.subscribe("partitia_widgets.things_controller.rate_limited") do |*, payload|
      events << payload
    end

    rendered = @controller_class.new.over_limit

    assert_equal :too_many_requests, rendered[:status]
    assert_includes rendered[:html], "<h1>Too many requests</h1>"
    assert_equal 1, events.size
    expected = { limit: "widgets", to: 2, within: 60, action: "limited", controller: "partitia/widgets/things" }

    assert_equal expected, events.first.slice(*expected.keys)
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  test "answers plain text to a non-HTML client" do
    controller = @controller_class.new
    controller.client = :json

    rendered = controller.over_limit

    assert_equal :too_many_requests, rendered[:status]
    assert_match(/Too many requests/, rendered[:plain])
  end

  test "raises at class definition on an unknown name" do
    assert_raises(Partitia::Support::RateLimit::UnknownLimit) do
      Class.new do
        def self.rate_limit(**) = nil
        include Partitia::Support::RateLimiting
        partitia_rate_limit :nope
      end
    end
  end
end
