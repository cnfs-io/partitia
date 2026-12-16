# frozen_string_literal: true

require "active_support"
require "active_support/parameter_filter"
require_relative "config"

module Partitia
  module Support
    # What must never be logged, attached to a span or reported: one list for request params,
    # logs, Rails.event payloads and spans (the partitia gems review, rec 10). It is the app's
    # `config.filter_parameters` (Rails' own, partial matches: :passw matches "password",
    # :email "contact_email"), plus:
    #
    #   DEFAULT_FIELDS     the family's identity, session and token names, matched exactly
    #                      (`sub` is not "subdomain", `code` not "country_code")
    #   additional_fields  the app's or a gem's, partial matches like filter_parameters
    #                      (config/partitia_redaction.yml, credentials.partitia_redaction,
    #                      PARTITIA_REDACTION_ADDITIONAL_FIELDS=ssn,date_of_birth)
    #
    # Filtering is ActiveSupport::ParameterFilter's: nested hashes and arrays of hashes, at any
    # depth. support's railtie adds DEFAULT_FIELDS and additional_fields to the app's
    # filter_parameters, so Rails' request logs and Rails.event filter the same names.
    #
    #   RedactionConfig.filter(email: "a@b.c", user: { email: "a@b.c" })
    #   # => { email: "[FILTERED]", user: { email: "[FILTERED]" } }
    #   RedactionConfig.redact(email: "a@b.c", id: 7)   # => { id: 7 }: the filtered keys dropped
    class RedactionConfig < Config
      config_name :partitia_redaction

      # Matched exactly (as whole keys)
      DEFAULT_FIELDS = %i[
        sub subject email
        access_key_id principal_id
        session_id sid session
        id_token access_token refresh_token code code_verifier
        client_secret secret password hmac_key
      ].freeze

      MASK = ActiveSupport::ParameterFilter::FILTERED

      attr_config additional_fields: []

      class << self
        # DEFAULT_FIELDS ∪ additional_fields, as symbols: the names a payload guard checks
        # (`payload.keys & sensitive_fields == []`). filter_parameters' partial patterns are not
        # in it; sensitive_field? and filter apply them.
        def sensitive_fields
          (DEFAULT_FIELDS + additional).uniq
        end

        # Whether a key with this name is filtered (any rule: exact, partial, the app's)
        def sensitive_field?(name)
          parameter_filter.filter(name.to_s => "x")[name.to_s] == MASK
        end

        # The filters to give ParameterFilter (and the app's filter_parameters): DEFAULT_FIELDS
        # anchored, additional_fields as given. Built once (parameter_filter reads them on every
        # event); reset_instance! forgets them
        def filters
          @filters ||= (DEFAULT_FIELDS.map { |f| /\A#{Regexp.escape(f.to_s)}\z/i } + additional).freeze
        end

        # A deep copy with every sensitive value masked ("[FILTERED]")
        def filter(hash) = parameter_filter.filter(hash)

        # A deep copy with every sensitive entry removed: for span attributes, where a masked
        # value is noise
        def redact(hash) = drop_masked(filter(hash))

        # The app's filter_parameters (ActiveSupport.filter_parameters, which Rails fills from
        # config.filter_parameters after initialize) and filters, in one ParameterFilter; built
        # again when either changes
        def parameter_filter
          all = ActiveSupport.filter_parameters + filters
          key = all.hash
          return @parameter_filter if @parameter_filter_key == key

          @parameter_filter_key = key
          @parameter_filter = ActiveSupport::ParameterFilter.new(all, mask: MASK)
        end

        def reset_instance!
          @parameter_filter = @parameter_filter_key = @filters = nil
          super
        end

        private

        def additional = Array(instance.additional_fields).flat_map { |f| f.to_s.split(",") }.map(&:strip).reject(&:empty?).map(&:to_sym)

        def drop_masked(value)
          case value
          when Hash then value.each_with_object({}) { |(k, v), out| out[k] = drop_masked(v) unless v == MASK }
          when Array then value.reject { |v| v == MASK }.map { |v| drop_masked(v) }
          else value
          end
        end
      end
    end

    if defined?(::Rails::Railtie)
      class RedactionConfig
        # One list (above): the family's names join the app's filter_parameters once its
        # initializers have run, before Rails hands the list to ActiveSupport (Rails.event's
        # payload filter) and ActionDispatch (request params in the log)
        class Railtie < ::Rails::Railtie
          initializer "partitia_support.filter_parameters", after: :load_config_initializers do |app|
            app.config.filter_parameters |= Partitia::Support::RedactionConfig.filters
          end
        end
      end
    end
  end
end
