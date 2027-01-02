require "anfs/model"
require "partitia/support"
require "partitia/anfs/version"
require "partitia/anfs/errors"
require "partitia/anfs/config"
require "partitia/anfs/grants"
require "partitia/anfs/gateway"
require "partitia/anfs/engine"

module Partitia
  # anfs's records in a Rails app: a thin adapter over anfs-model (anfs-sbfx0), anfs's own
  # ActiveModel models over its Ruby SDK. anfs ships the models (Anfs::Space, Anfs::Model::Dsm::Item, ...: one
  # per noun of the toolkit API, generated); this engine gives them the app's client (its config,
  # one per process), checks the grant before a write leaves, makes each call a span and each
  # write a Rails.event, and maps their errors to HTTP statuses (engine.rb).
  #
  #   Anfs::Space.where(organization: "anfs")
  #   Anfs::Space.find("anfs").children
  #   Anfs::Model::Dsm::Item.where(space: "anfs", state: "draft")
  #   item.state = "done"; item.save                 # under the write grant
  #   Partitia::Anfs.client.dsm.question.list(space: "anfs")   # the SDK itself, for a noun no model has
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

      # What anfs-model's models call (::Anfs::Model.client): the client, through the engine
      def gateway = (@gateway ||= Gateway.new)

      # Which calls are writes (Grants), for the anfs the client calls
      def grants = @lock.synchronize { @grants ||= Grants.new }

      # A transport the client uses in place of the configured one: an ::Anfs::SDK::Transport::Fake
      # in a test (Partitia::Anfs::TestHelper), or a host's own. nil: the config's.
      attr_reader :transport

      def transport=(transport)
        reset!
        @transport = transport
      end

      # Whether the app may write (partitia_anfs.grant is write)
      def write? = config.write?

      # Raises the SDK's Refused unless the app may write: a write fails here, before any request,
      # when the grant is read (anfs would refuse it too)
      def writable!(method)
        return if write?

        raise SDK::Refused.new("#{method} needs the write grant; partitia_anfs.grant is #{config.grant} " \
                               "(set grant: write and the write token, PARTITIA_ANFS_GRANT=write)", code: -32_002)
      end

      # Closes the client's connection and forgets it and the grants it was told (the next call
      # builds it again from the config): after a config change, and in tests
      def reset!
        @lock.synchronize do
          @client&.close
          @client = nil
          @grants = nil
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

::Anfs::Model.client = Partitia::Anfs.gateway
