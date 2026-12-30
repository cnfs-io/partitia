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
    #   Anfs::Space.all.map(&:space)             # => ["acme"]
    #   fake.asked.map(&:method)                 # => ["wsm.space.list"]
    #   stub_anfs(grant: "write") { |method, params, streaming| ... }
    #
    # Results as Fake takes them: a method's result by method, or by [method, params]; Fake.error,
    # Fake.failed, Fake.unreachable for the errors. A read of a tool the SDK does not know needs its
    # grant (else it is a write: Grants), as rpc.discover gives it for that method:
    #   stub_anfs([ "rpc.discover", { "method" => "acme.quote.list" } ] =>
    #               { "methods" => [ { "name" => "acme.quote.list", "x-anfs-grant" => "read" } ] }, ...)
    # Every test ends with the client reset.
    module TestHelper
      Fake = ::Anfs::SDK::Transport::Fake

      def self.included(base)
        base.teardown { reset_anfs } if base.respond_to?(:teardown)
      end

      # The fake every call goes to now, at grant (read unless given)
      def stub_anfs(results = nil, grant: "read", **table, &block)
        fake = Fake.new(results, **table, &block)
        Partitia::Anfs.transport = fake
        Partitia::Anfs.config.grant = grant
        fake
      end

      def reset_anfs
        Partitia::Anfs.reset!
        Partitia::Anfs::Config.reset_instance!
      end
    end
  end
end
