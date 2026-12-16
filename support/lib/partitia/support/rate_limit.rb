# frozen_string_literal: true

require "active_support/concern"
require "active_support/notifications"
require "active_support/i18n"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/string/inflections"
require "active_support/core_ext/integer/time"
require_relative "config"
require_relative "instrumentable"
require_relative "system_page"

module Partitia
  module Support
    # Named rate limits over Rails' `rate_limit` (Rails 7.2+), for any endpoint.
    #
    # An engine registers a limit's defaults; the app overrides them in
    # config/partitia_rate_limits.yml (or credentials / ENV); a controller applies
    # one by name:
    #
    #   Partitia::Support::RateLimit.register(:sign_in, to: 20, within: 60)   # engine, at load
    #
    #   # config/partitia_rate_limits.yml
    #   production:
    #     limits:
    #       sign_in: { to: 10, within: 60 }
    #
    #   class SessionsController < ApplicationController
    #     include Partitia::Support::RateLimiting
    #     partitia_rate_limit :sign_in, only: %i[new callback]
    #   end
    #
    # `to` is the number of requests allowed per client IP in `within` seconds.
    # Counts live in the controller's cache store (Rails.cache by default), so a
    # :null_store never limits. Over the limit, the response is the system page
    # "partitia/support/rate_limited" with 429, and a `<component>.<controller>.rate_limited`
    # notification is emitted.
    module RateLimit
      class UnknownLimit < ArgumentError; end

      # The app's overrides: limits: { <name>: { to:, within: } }.
      class Config < Partitia::Support::Config
        config_name :partitia_rate_limits

        attr_config limits: {}
      end

      class << self
        # The defaults engines registered: name => { to:, within: }.
        def defaults
          @defaults ||= {}
        end

        # Register (or replace) a named limit's defaults. `within` is seconds.
        def register(name, to:, within:)
          defaults[name.to_sym] = { to: Integer(to), within: Integer(within) }
        end

        # The limit for `name`: the registered defaults with the app's override
        # merged over them. Raises UnknownLimit when neither defines it.
        def fetch(name)
          name = name.to_sym
          override = (Config.limits || {}).to_h.deep_symbolize_keys[name]
          raise UnknownLimit, "unknown rate limit #{name.inspect} (registered: #{defaults.keys.join(', ')})" \
            unless defaults.key?(name) || override

          limit = (defaults[name] || {}).merge((override || {}).slice(:to, :within).compact)
          missing = %i[to within] - limit.keys
          raise UnknownLimit, "rate limit #{name.inspect} lacks #{missing.join(', ')}" if missing.any?

          { to: Integer(limit[:to]), within: Integer(limit[:within]) }
        end

        # Store classes whose counts aren't shared by every process: a null store
        # never counts, a memory store counts per process (per Puma worker).
        UNSHARED_STORES = %w[ActiveSupport::Cache::NullStore ActiveSupport::Cache::MemoryStore].freeze

        # Warn (once, at boot in production: the railtie) when the controllers'
        # cache store can't hold a rate limit. Returns whether it warned.
        def warn_unless_shared_store(store, logger)
          return false unless UNSHARED_STORES.include?(store.class.name)

          logger&.warn("partitia-support: rate limits won't hold: the controllers' cache store is " \
                       "#{store.class.name.demodulize} (a null store never counts, a memory store counts per " \
                       "process). Set config.cache_store (or config.action_controller.cache_store) to a " \
                       "shared store: Solid Cache, Redis or Memcached")
          true
        end

        # Forget registered defaults and the memoized config (specs).
        def reset!
          @defaults = nil
          Config.reset_instance!
        end
      end
    end

    # The controller side: `partitia_rate_limit <name>, only:/except:`.
    module RateLimiting
      extend ActiveSupport::Concern

      TEMPLATE = "partitia/support/rate_limited"

      class_methods do
        # Apply the named limit (RateLimit.fetch: raises on an unknown name, at
        # class load). Its values are read when the class is defined.
        def partitia_rate_limit(name, only: nil, except: nil)
          limit = Partitia::Support::RateLimit.fetch(name)
          rate_limit(to: limit[:to], within: limit[:within].seconds, name: name.to_s,
                     with: -> { partitia_rate_limited(name, limit) },
                     **{ only:, except: }.compact)
        end
      end

      private

      # The one response for every limit: an instrumented event, then a 429 system
      # page (the host overrides it at app/views/partitia/support/rate_limited.html.erb).
      def partitia_rate_limited(name, limit)
        event = Partitia::Support::Instrumentable.event_name(self.class.name, :rate_limited)
        ActiveSupport::Notifications.instrument(event, limit: name.to_s, to: limit[:to], within: limit[:within],
                                                       controller: controller_path, action: action_name)
        Partitia::Support::SystemPage.render(
          self, TEMPLATE,
          status: :too_many_requests,
          title: I18n.t("partitia_support.rate_limited.title", default: "Too many requests"),
          message: I18n.t("partitia_support.rate_limited.message",
                          default: "Too many requests. Wait a minute and try again.")
        )
      end
    end
  end
end
