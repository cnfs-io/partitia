module Partitia
  module Support
    module Telemetry
      # `notif!` in the app's console (partitia-dev's IRB console): toggles a subscriber that
      # logs every partitia notification as it is published (name, duration, payload), so the
      # emit side can be watched without the SDK, a collector or the container stack. It
      # listens on the prefixes the span bridge uses, so what it shows is what becomes spans.
      #
      #   notif!   # => telemetry notif ON
      #   notif!   # => telemetry notif OFF
      #
      # Registered with partitia-dev's console by the railtie's `console` block (console
      # sessions only). Only `notif!` is a console command; the helpers have prefixed names to
      # stay out of the console's command space.
      module Console
        module_function

        # Register `notif!` with partitia-dev's console; nothing without partitia-dev
        def install!
          return unless defined?(Partitia::Dev)

          Partitia::Dev.console do |c|
            c.command(:notif!) { Partitia::Support::Telemetry::Console.notif! }
          end
        end

        # Subscribed: unsubscribe; else subscribe. Returns the resulting state (notif).
        def notif!
          if @subscriber.nil?
            matcher = /\A(?:#{Partitia::Support::Telemetry.prefixes.map { |p| Regexp.escape(p) }.join("|")})/
            @subscriber = ActiveSupport::Notifications.subscribe(matcher) do |name, start, finish, _id, payload|
              ms = ((finish - start) * 1000).round(1)
              partitia_telemetry_log("#{name} (#{ms}ms) #{partitia_telemetry_format_payload(payload)}")
            end
          else
            ActiveSupport::Notifications.unsubscribe(@subscriber)
            @subscriber = nil
          end

          notif
        end

        def notif = "telemetry notif #{@subscriber.nil? ? "OFF" : "ON"}"

        # Without the error keys (objects that render as noise) and the span bridge's own
        def partitia_telemetry_format_payload(payload)
          payload.reject { |k, _| %i[exception exception_object].include?(k) || k.to_s.start_with?("__") }.inspect
        end

        def partitia_telemetry_log(message)
          line = "[telemetry] #{message}"
          if defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
            Rails.logger.debug(line)
          else
            puts line
          end
        end
      end
    end
  end
end
