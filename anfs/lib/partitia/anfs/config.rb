require "partitia/support"

module Partitia
  module Anfs
    # Where the toolkit API is and what the app may do there. A Partitia::Support::Config
    # (anyway_config): config/partitia_anfs.yml, then credentials.partitia_anfs, then
    # PARTITIA_ANFS_* (ARCHITECTURE §4).
    #
    #   url          nil (the default): this machine's socket, as the SDK finds it (macOS:
    #                tcp://127.0.0.1 at the port in $ANFS_STATE_HOME/rpc/port, its token file
    #                rpc/token.<grant>; Linux: $XDG_RUNTIME_DIR/anfs/rpc.sock, rpc-write.sock).
    #                Else tcp://host:port or unix:///path, with token or token_file. Never
    #                exec: (a pipe to `anfs rpc`): the engine starts no process, as the SDK's
    #                pipe would inherit the app's whole environment, its secrets too
    #   token_file   the token's file, for url (~/.local/state/anfs/rpc/token.read): the SDK
    #                reads it; the engine never does
    #   token        the token itself, a SECRET: credentials or PARTITIA_ANFS_TOKEN only (pcm gives
    #                a container ANFS_RPC_URL and ANFS_RPC_TOKEN: map them to PARTITIA_ANFS_URL
    #                and PARTITIA_ANFS_TOKEN)
    #   grant        read (the default) or write: the token's, and what the models may do. A
    #                write under read fails before any request (Refused)
    #   timeout      seconds the app waits for a call (15, so a slow anfs can't hold a Puma thread
    #                for the SDK's 90). anfs's own limit on the call (rpc_timeout) is no setting:
    #                it is a call's param, for one known to be long, and the client then waits that
    #                and 5 s more (gateway.call("pcm.container.install", { ..., "rpc_timeout" => 300 }))
    #   version_check  the SDK's check of anfs's version before the first call (true); false
    #                for development against an anfs of another line
    class Config < Partitia::Support::Config
      GRANTS = %w[read write].freeze

      config_name :partitia_anfs

      attr_config :url, :token, :token_file,
                  grant: "read",
                  timeout: 15,
                  version_check: true

      # A token of digits stays a String, as a url would: anyway_config casts what
      # ENV gives otherwise ("123" an Integer, "t" true)
      coerce_types url: :string, token: :string, token_file: :string, grant: :string,
                   timeout: :float, version_check: :boolean

      on_load :check_grant, :check_url

      def write? = grant.to_s == "write"

      # Anfs.client's options for this config
      def client_options
        options = { grant: grant.to_s, timeout: timeout&.to_f, version_check: version_check ? true : false }
        return options.merge(socket: true) if url.blank?

        options[:url] = url
        if token.present? then options[:token] = token
        elsif token_file.present? then options[:token_file] = File.expand_path(token_file)
        end
        options
      end

      private

      URL = %r{\A(tcp://[^/\s]+:\d+|unix:///\S+)\z}

      def check_url
        return if url.blank? || url.match?(URL)

        raise ConfigurationError, "partitia_anfs url is tcp://host:port or unix:///path, not #{url.inspect} " \
                                  "(no exec:: the engine starts no process)"
      end

      def check_grant
        return if GRANTS.include?(grant.to_s)

        raise ConfigurationError, "partitia_anfs grant is read or write, not #{grant.inspect}"
      end
    end
  end
end
