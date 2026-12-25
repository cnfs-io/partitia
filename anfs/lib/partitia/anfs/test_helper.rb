require "anfs/sdk/fake"
require "partitia/anfs"

module Partitia
  module Anfs
    # For a host's tests: anfs answered in process, no socket (anfs-sdk's Transport::Fake).
    #
    #   require "partitia/anfs/test_helper"
    #   class ActiveSupport::TestCase
    #     include Partitia::Anfs::TestHelper
    #   end
    #
    #   fake = stub_anfs("wsm.space.list" => [ { "space" => "acme", "status" => "ok" } ])
    #   Partitia::Anfs::Space.all.map(&:name)   # => ["acme"]
    #   fake.asked.map(&:method)                 # => ["wsm.space.list"]
    #   stub_anfs(grant: "write") { |method, params, streaming| ... }
    #
    # Results as Fake takes them: a method's result by method, or by [method, params]; Fake.error,
    # Fake.failed, Fake.unreachable for the errors. Every test ends with the client reset.
    module TestHelper
      Fake = ::Anfs::SDK::Transport::Fake

      def self.included(base)
        base.teardown { reset_anfs } if base.respond_to?(:teardown)
      end

      # The fake every call goes to now, at grant (read unless given)
      def stub_anfs(results = nil, grant: "read", space: nil, **table, &block)
        fake = Fake.new(results, **table, &block)
        Partitia::Anfs.transport = fake
        Partitia::Anfs.config.grant = grant
        Partitia::Anfs.config.space = space
        fake
      end

      def reset_anfs
        Partitia::Anfs.reset!
        Partitia::Anfs::Config.reset_instance!
      end
    end
  end
end
