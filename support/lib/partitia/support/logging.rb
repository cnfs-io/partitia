require "active_support/concern"
require "logger"

module Partitia
  module Support
    # Tagged, per-component logging with independent per-tag verbosity and a
    # host-swappable backend.
    #
    #   module Okf
    #     class Button
    #       include Partitia::Support::Logging
    #
    #       def render
    #         logger.debug { "rendering #{self.class}" }
    #       end
    #     end
    #   end
    #
    # `Okf::Button` gets a logger tagged `okf` (the first namespace segment; see
    # Partitia::Support.component_tag). The host controls verbosity independently per
    # tag and can swap the underlying backend.
    #
    # This is a deliberately thin, independent layer — NOT a wrapper over
    # ActiveSupport::TaggedLogging/BroadcastLogger. Rails' single global level
    # can't give per-gem verticality, and wrapping TaggedLogging would reintroduce
    # the Rails coupling this gem exists to avoid. The backend defaults to
    # Rails.logger only when Rails is already present, else a plain stdlib Logger,
    # so the mixin is fully usable pre-boot in a non-Rails context.
    module Logging
      extend ActiveSupport::Concern

      LEVELS = %i[debug info warn error fatal].freeze

      # Instances delegate to their class-level logger so every instance of a
      # class shares one tagged logger.
      def logger
        self.class.logger
      end

      class_methods do
        def logger
          @logger ||= Partitia::Support::Logging.build_for(name)
        end
      end

      class << self
        # Explicit host override wins; otherwise resolve a sensible default each
        # call so the degrade path (Rails absent) and host swaps both take effect
        # even for already-built TaggedLoggers.
        def backend
          @backend || default_backend
        end

        attr_writer :backend

        # Opt-in log↔trace bridge. When true AND OpenTelemetry is loaded in the
        # host (only the case when the app configured an OTel SDK, partitia:support:telemetry) AND a
        # recording span is on the context, each emitted line is mirrored as a
        # span event on that span. Default OFF: correlation is deliberately opt-in.
        # `partitia-support` never hard-references OpenTelemetry — the emit path reaches
        # it only through a runtime `defined?` probe (see TaggedLogger#bridge_span).
        def bridge_to_spans
          @bridge_to_spans || false
        end

        attr_writer :bridge_to_spans

        # Per-tag verbosity registry. `levels[:default]` is the floor; a string
        # key overrides one tag, e.g. `levels["okf"] = :debug`.
        def levels
          @levels ||= { default: :info }
        end

        # The effective level for a tag: its own override, else the floor, else :info.
        def level_for(tag)
          levels[tag] || levels[:default] || :info
        end

        def build_for(name)
          TaggedLogger.new(Partitia::Support.component_tag(name))
        end

        # Reset memoized state — used by specs to isolate examples.
        def reset!
          @backend = nil
          @levels = nil
          @bridge_to_spans = nil
        end

        private

        def default_backend
          if defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
            Rails.logger
          else
            ::Logger.new($stdout)
          end
        end
      end

      # Wraps the shared backend: prefixes each line with `[tag]` and filters by
      # the per-tag level. Supports the block form and never evaluates the block
      # when the level is disabled.
      class TaggedLogger
        attr_reader :tag

        def initialize(tag)
          @tag = tag
        end

        LEVELS.each do |level|
          define_method(level) do |message = nil, &block|
            return false unless enabled?(level)

            # Evaluate the block exactly once; the value feeds both the backend
            # line and (when bridging) the span event.
            message = block.call if block
            result = Partitia::Support::Logging.backend.public_send(level, "[#{@tag}] #{message}")
            bridge_span(message, level) if Partitia::Support::Logging.bridge_to_spans
            result
          end

          # Level predicate (`info?`, `debug?`, …). Rails and other Logger-aware
          # callers probe these before building an expensive message, and because
          # this logger is now mixed onto every ApplicationController, the render
          # path calls them every request. Answer from the per-tag level so the
          # predicate matches what an actual emit at that level would do.
          define_method("#{level}?") { enabled?(level) }
        end

        # True when a call at `level` clears the tag's configured floor.
        def enabled?(level)
          LEVELS.index(level) >= LEVELS.index(Partitia::Support::Logging.level_for(@tag))
        end

        # Logger#add (and #log): the severity as an Integer (Logger::INFO) or a name, the
        # message, or the progname when there is none, or the block. Tagged and filtered like
        # the level methods; UNKNOWN always passes.
        def add(severity, message = nil, progname = nil, &block)
          level = SEVERITIES[severity] || severity.to_s.downcase.to_sym
          return true if LEVELS.include?(level) && !enabled?(level)

          message = block ? block.call : progname if message.nil?
          result = Partitia::Support::Logging.backend.add(severity_of(level), "[#{@tag}] #{message}")
          bridge_span(message, level) if Partitia::Support::Logging.bridge_to_spans
          result
        end
        alias log add

        # The Logger level this tag emits at: the stricter of the tag's floor and the
        # backend's own level. Setting it sets the tag's floor (Logging.levels), never the
        # shared backend's.
        def level
          own = ::Logger::Severity.const_get(Partitia::Support::Logging.level_for(@tag).to_s.upcase)
          backend = Partitia::Support::Logging.backend
          backend.respond_to?(:level) ? [ own, backend.level ].max : own
        end

        def level=(value)
          level = SEVERITIES[value] || value.to_s.downcase.to_sym
          raise ArgumentError, "invalid log level: #{value.inspect}" unless LEVELS.include?(level)

          Partitia::Support::Logging.levels[@tag] = level
        end

        # Everything else a Logger answers (silence, tagged, formatter, <<, progname,
        # broadcast_to, ...) is the backend's: callers that take `logger` for a Logger work.
        def method_missing(name, ...)
          backend = Partitia::Support::Logging.backend
          return super unless backend.respond_to?(name)

          backend.public_send(name, ...)
        end

        def respond_to_missing?(name, include_private = false)
          Partitia::Support::Logging.backend.respond_to?(name) || super
        end

        SEVERITIES = { ::Logger::DEBUG => :debug, ::Logger::INFO => :info, ::Logger::WARN => :warn,
                       ::Logger::ERROR => :error, ::Logger::FATAL => :fatal, ::Logger::UNKNOWN => :unknown }.freeze

        private

        def severity_of(level) = SEVERITIES.key(level) || ::Logger::UNKNOWN

        # Attach this line to the currently-active span as a span event, if any.
        # Reaches OpenTelemetry ONLY through a runtime `defined?` probe so
        # `partitia-support` keeps zero OTel dependency at load time — the constant is
        # recording only when the host configured an OTel SDK. Silent when
        # no span is on the context (the common case) or the span is non-recording.
        # `log.tag` preserves the line's own component identity even when it rides a
        # span opened by a different component's instrument(...) block.
        def bridge_span(message, level)
          return unless defined?(OpenTelemetry)

          span = OpenTelemetry::Trace.current_span
          return unless span.recording?

          span.add_event(
            message.to_s,
            attributes: { "log.severity" => level.to_s, "log.tag" => @tag }
          )
        end
      end
    end
  end
end
