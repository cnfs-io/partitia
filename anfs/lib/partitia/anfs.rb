require "anfs/sdk"
require "partitia/support"
require "partitia/anfs/version"
require "partitia/anfs/errors"
require "partitia/anfs/config"
require "partitia/anfs/engine"

module Partitia
  # anfs's toolkit API (`anfs rpc`) in Rails idioms, over anfs-sdk, the Ruby client anfs ships
  # for it (anfs-g61vs: the toolkit API is the one contract, the client anfs's, this engine cnfs's).
  #
  # One client per process, shared by every thread: the SDK's socket is one kept connection
  # with several requests in flight, reconnecting after a drop, 30 s idle or a fork. It talks
  # to the anfs on this host (same host first: the machine's socket, or url and a token), at
  # the grant the app is given (read unless partitia_anfs.grant is write).
  #
  # The models are Partitia::Anfs::Space (wsm), Item, Question and Document (dsm) and Report
  # (the documents rsm writes into a docs store). Every error the SDK raises reaches the app
  # as one of the engine's (errors.rb).
  #
  #   Partitia::Anfs::Space.find("anfs").items(state: "draft")
  #   Partitia::Anfs.client.dsm.item.list(space: "anfs")   # the SDK itself, for a verb no model has
  module Anfs
    # The SDK's own namespace: inside Partitia, a bare Anfs is this module
    SDK = ::Anfs::SDK

    @lock = Mutex.new

    class << self
      def config = Config.instance

      # The shared ::Anfs::SDK::Client, built on first use from the config (Config#client_options)
      def client
        @lock.synchronize { @client ||= ::Anfs.client(**client_options) }
      end

      # A transport the client uses in place of the configured one: an ::Anfs::SDK::Transport::Fake
      # in a test (Partitia::Anfs::TestHelper), or a host's own. nil: the config's.
      attr_reader :transport

      def transport=(transport)
        reset!
        @transport = transport
      end

      # Whether the app may write (partitia_anfs.grant is write)
      def write? = config.write?

      # Raises Refused unless the app may write: a write fails here, before any request, when
      # the grant is read (anfs would refuse it too)
      def writable!(method)
        return if write?

        raise Refused, "#{method} needs the write grant; partitia_anfs.grant is #{config.grant} " \
                       "(set grant: write and the write token, PARTITIA_ANFS_GRANT=write)"
      end

      # The space a model's verb reads when it is given none (partitia_anfs.space)
      def space!(space)
        space = space.presence || config.space.presence
        space || raise(ArgumentError, "space: is required (or set partitia_anfs.space, PARTITIA_ANFS_SPACE)")
      end

      # Closes the client's connection and forgets it (the next call builds it again from the
      # config): after a config change, and in tests
      def reset!
        @lock.synchronize do
          @client&.close
          @client = nil
        end
        @transport = nil
      end

      private

      def client_options
        options = config.client_options
        transport ? options.except(:url, :token, :token_file, :socket).merge(transport:) : options
      end
    end
  end
end
