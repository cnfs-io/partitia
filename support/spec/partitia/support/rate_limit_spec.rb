# frozen_string_literal: true

require "logger"
require "tmpdir"

RSpec.describe Partitia::Support::RateLimit do
  after do
    described_class.reset!
    ENV.delete("PARTITIA_RATE_LIMITS_LIMITS__SIGN_IN__TO")
  end

  describe ".fetch" do
    it "returns a registered limit's defaults" do
      described_class.register(:sign_in, to: 20, within: 60)

      expect(described_class.fetch(:sign_in)).to eq(to: 20, within: 60)
    end

    it "merges the app's override over the registered defaults" do
      described_class.register(:sign_in, to: 20, within: 60)
      ENV["PARTITIA_RATE_LIMITS_LIMITS__SIGN_IN__TO"] = "5"
      described_class::Config.reset_instance!

      expect(described_class.fetch("sign_in")).to eq(to: 5, within: 60)
    end

    it "warns when the store can't hold a limit (null or memory store), not for a shared one" do
      require "active_support/cache"
      logger = instance_double(Logger, warn: nil)

      expect(described_class.warn_unless_shared_store(ActiveSupport::Cache::NullStore.new, logger)).to be(true)
      expect(described_class.warn_unless_shared_store(ActiveSupport::Cache::MemoryStore.new, logger)).to be(true)
      expect(logger).to have_received(:warn).with(/rate limits won't hold: .* is MemoryStore/)
      expect(described_class.warn_unless_shared_store(ActiveSupport::Cache::FileStore.new(Dir.tmpdir), logger))
        .to be(false)
    end

    it "raises on an unknown name" do
      expect { described_class.fetch(:nope) }.to raise_error(described_class::UnknownLimit, /unknown rate limit :nope/)
    end
  end
end

# The controller API the concern uses, recorded: Rails' rate_limit macro (its
# with: callable is run as Rails would, in the controller), controller_path,
# action_name, and SystemPage's respond_to/template_exists?/render. Rails-free,
# like the rest of this suite; cognito's request specs cover the real thing.
RateLimitSpecFormat = Struct.new(:client) do
  def html
    yield if client == :html
  end

  def any
    yield unless client == :html
  end
end

RSpec.describe Partitia::Support::RateLimiting do
  after { Partitia::Support::RateLimit.reset! }

  let(:controller_class) do
    Class.new do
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
      def respond_to = yield(RateLimitSpecFormat.new(client || :html))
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

  before { Partitia::Support::RateLimit.register(:widgets, to: 2, within: 60) }

  it "wraps Rails' rate_limit with the named limit, passing only:/except: through" do
    options = controller_class.rate_limits.first

    expect(options).to include(to: 2, within: 60.seconds, name: "widgets", only: :limited)
    expect(options).not_to have_key(:except)
  end

  it "answers a 429 system page past the limit, and emits rate_limited" do
    events = []
    subscriber = ActiveSupport::Notifications.subscribe("partitia_widgets.things_controller.rate_limited") do |*, payload|
      events << payload
    end

    rendered = controller_class.new.over_limit

    expect(rendered).to include(status: :too_many_requests)
    expect(rendered[:html]).to include("<h1>Too many requests</h1>")
    expect(events.size).to eq(1)
    expect(events.first).to include(limit: "widgets", to: 2, within: 60, action: "limited",
                                   controller: "partitia/widgets/things")
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  it "answers plain text to a non-HTML client" do
    controller = controller_class.new
    controller.client = :json

    expect(controller.over_limit).to include(status: :too_many_requests, plain: /Too many requests/)
  end

  it "raises at class definition on an unknown name" do
    expect do
      Class.new do
        def self.rate_limit(**) = nil
        include Partitia::Support::RateLimiting
        partitia_rate_limit :nope
      end
    end.to raise_error(Partitia::Support::RateLimit::UnknownLimit)
  end
end
