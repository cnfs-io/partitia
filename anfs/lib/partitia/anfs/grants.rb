require "partitia/support/logging"

module Partitia
  module Anfs
    # Which calls are writes: the one place that says so (the gateway asks it). Of a method the SDK
    # was generated with, the SDK says it (SDK.grant_of). Any other (a tool opened by its own
    # package) anfs says it of, in rpc.discover asked for that method: x-anfs-grant, x-anfs-write-if
    # (the param that makes a read a write) and the params marked x-anfs-sensitive. That takes anfs
    # a second or two, so what it says is kept; a method it did not name, or a failed lookup, is
    # asked for again at most once in RETRY seconds. Only a grant that says read is a read: a
    # terminal's, none, an unknown method and a failed lookup are writes.
    class Grants
      # Seconds between two lookups of a method: one nobody has must not cost each request one
      RETRY = 60

      def initialize
        @lock = Mutex.new
        @lookups = {}
      end

      def write?(method, params = {})
        return SDK.grant_of(method, params) != "read" if SDK::GRANTS.key?(method)

        found = lookup(method).found
        return true unless found && found["x-anfs-grant"] == "read"

        params.to_h.any? { |name, _| name.to_s == found["x-anfs-write-if"] }
      end

      # The names of the method's params anfs marks sensitive. None for a method the SDK knows: the
      # SDK has no table of them, and a lookup would make the first write of each method wait for it
      def sensitive(method)
        return [] if SDK::GRANTS.key?(method)

        Array(lookup(method).found&.fetch("params", nil)).grep(Hash).select { it["x-anfs-sensitive"] == true }.map { it["name"] }
      end

      private

      def lookup(method) = @lock.synchronize { @lookups[method] ||= Lookup.new(method) }

      # One method in rpc.discover; its own lock, so a slow lookup holds up only that method's calls
      class Lookup
        include Partitia::Support::Logging

        def initialize(method)
          @method = method
          @lock = Mutex.new
        end

        # The method as rpc.discover has it, nil when anfs did not say
        def found
          @found || @lock.synchronize do
            @found ||= (discover if @asked_at.nil? || now - @asked_at >= RETRY)
          end
        end

        private

        def discover
          document = Partitia::Anfs.gateway.call("rpc.discover", { "method" => @method })
          methods = document["methods"] if document.is_a?(Hash)
          Array(methods).grep(Hash).find { it["name"] == @method } || missed("not in its answer")
        rescue SDK::Error => e
          missed(e.class)
        ensure
          @asked_at = now
        end

        def missed(why)
          logger.warn { "rpc.discover gave no grant of #{@method} (#{why}): it is a write for #{RETRY} s" }
          nil
        end

        def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
      private_constant :Lookup
    end
  end
end
