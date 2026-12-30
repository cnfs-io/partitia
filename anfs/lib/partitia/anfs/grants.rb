require "partitia/support/logging"

module Partitia
  module Anfs
    # Which calls are writes: the one place that says so (the gateway asks it). A method the SDK
    # was generated with has its grant in the SDK's GRANTS. Any other (a tool opened by its own
    # package) says it in rpc.discover, the API's own document of what is installed: x-anfs-grant,
    # and x-anfs-write-if, the param that makes a read a write. The document takes anfs seconds to
    # make, so it is asked for by the first method GRANTS lacks, kept, and asked for again when a
    # method is not in it (a tool installed since), at most once in RETRY seconds. Only a grant
    # that says read is a read: a terminal's, none, an unknown method and a failed lookup are
    # writes.
    class Grants
      include Partitia::Support::Logging

      # Seconds between two lookups: a method nobody has must not cost each request one
      RETRY = 60

      def initialize
        @lock = Mutex.new
        @methods = {}
      end

      def write?(method, params = {})
        return SDK::GRANTS[method] != "read" if SDK::GRANTS.key?(method)

        found = @methods[method] || discover(method)
        return true unless found && found["x-anfs-grant"] == "read"

        params.to_h.any? { |name, _| name.to_s == found["x-anfs-write-if"] }
      end

      private

      # The method in a document asked for now, unless another thread just did or it is too soon
      def discover(method)
        @lock.synchronize do
          @methods[method] || begin
            @methods = lookup || @methods if @asked_at.nil? || now - @asked_at >= RETRY
            @methods[method]
          end
        end
      end

      # Each method's grant by its name; nil when anfs did not say
      def lookup
        document = Partitia::Anfs.gateway.call("rpc.discover")
        methods = document["methods"] if document.is_a?(Hash)
        return missed("no methods in its answer") unless methods.is_a?(Array)

        methods.grep(Hash).to_h { [ it["name"], it.slice("x-anfs-grant", "x-anfs-write-if") ] }
      rescue SDK::Error => e
        missed(e.class)
      ensure
        @asked_at = now
      end

      def missed(why)
        logger.warn { "rpc.discover gave no grants (#{why}): the methods the SDK does not know are writes for #{RETRY} s" }
        nil
      end

      def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
