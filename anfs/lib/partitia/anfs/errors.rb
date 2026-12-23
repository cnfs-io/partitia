module Partitia
  module Anfs
    # What the engine raises: every error of the SDK (::Anfs::SDK::Error) reaches the app as one
    # of these, its cause the SDK's (error.cause). A host rescues these, never the SDK's; the
    # engine maps NotFound to 404, Refused to 403 and Unreachable to 503 (rescue_responses).
    class Error < StandardError
      # The SDK's error code (a JSON-RPC code, or the tool's exit status), when there is one
      attr_reader :code

      def initialize(message = nil, code: nil)
        super(message)
        @code = code
      end
    end

    # The config is wrong (an unknown grant)
    class ConfigurationError < Error; end

    # The toolkit API was not reached, closed, or did not respond (ConnectionError)
    class Unreachable < Error; end
    # No response within partitia_anfs.timeout (the SDK's Timeout)
    class Timeout < Unreachable; end

    # The anfs reached is not of the line this engine's anfs-sdk was generated for
    class Incompatible < Error; end

    # The token was not taken
    class Unauthorized < Error; end

    # A write under the read grant: anfs's refusal, or the engine's before any request
    class Refused < Error; end

    # No such space, item, question or document
    class NotFound < Error; end

    # The anfs reached does not open this verb to the toolkit API (MethodNotFound)
    class VerbUnavailable < Error; end

    # The request was not one the verb takes: params, or the command used wrongly (exit 64)
    class InvalidRequest < Error; end

    # A detached call of that name is running
    class Busy < Error; end

    # The tool exited N > 0 (a CallFailed the others do not cover)
    class CallFailed < Error
      attr_reader :exit_code, :command

      def initialize(message = nil, code: nil, exit_code: nil, command: nil)
        super(message, code:)
        @exit_code = exit_code
        @command = command
      end
    end

    # The verb needs a person at a terminal (exit 77): command is what they run
    class NeedsTerminal < CallFailed; end

    module Errors
      SDK = ::Anfs::SDK

      # The SDK's error classes, most specific first, and the engine's for each
      MAP = [
        [ SDK::Timeout, Timeout ],
        [ SDK::ConnectionError, Unreachable ],
        [ SDK::Incompatible, Incompatible ],
        [ SDK::Unauthorized, Unauthorized ],
        [ SDK::Refused, Refused ],
        [ SDK::MethodNotFound, VerbUnavailable ],
        [ SDK::InvalidParams, InvalidRequest ],
        [ SDK::InvalidRequest, InvalidRequest ],
        [ SDK::ParseError, InvalidRequest ],
        [ SDK::UsedWrongly, InvalidRequest ],
        [ SDK::Busy, Busy ],
        [ SDK::NeedsTerminal, NeedsTerminal ],
        [ SDK::CallFailed, CallFailed ],
        [ SDK::RemoteError, CallFailed ],
        [ SDK::Error, Error ]
      ].freeze

      module_function

      # The block's result; an SDK error raised as the engine's (its cause the SDK's)
      def translate
        yield
      rescue SDK::Error => e
        raise translated(e), cause: e
      end

      # The engine's error for an SDK error
      def translated(error)
        klass = MAP.find { |sdk, _| error.is_a?(sdk) }&.last || Error
        code = error.respond_to?(:code) ? error.code : nil
        return klass.new(error.message, code:) unless klass <= CallFailed

        klass.new(error.message, code:, exit_code: (error.exit_code if error.respond_to?(:exit_code)),
                                 command: (error.command if error.respond_to?(:command)))
      end
    end
  end
end
