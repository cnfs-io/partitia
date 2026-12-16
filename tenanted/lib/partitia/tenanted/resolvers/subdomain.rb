require "partitia/tenanted/resolvers/base"

module Partitia
  module Tenanted
    module Resolvers
      # Tenant from the request subdomain. The default and most common strategy.
      #
      #     acme.example.com        -> "acme"
      #     www.example.com         -> nil   (excluded)
      #     example.com             -> nil   (no subdomain)
      #     203.0.113.5             -> nil   (IP host, never a tenant)
      #     acme.staging.example.com -> "acme" (leftmost label by default)
      #     acme.172-31-16-185.sslip.io -> "acme" (an IP's wildcard DNS name)
      #     172-31-16-185.sslip.io  -> nil   (that IP's apex)
      #
      # Ported from Apartment's Subdomain/FirstSubdomain elevators, with two
      # improvements folded in:
      #
      #   * PublicSuffix-based parsing (when the gem is loadable) so multi-part
      #     and international TLDs resolve correctly (e.g. acme.example.co.uk ->
      #     "acme", not "example"). Apartment depends on public_suffix hard; we
      #     treat it as a soft enhancement and fall back to a leftmost-label
      #     parse so the resolver still works in a lean app without it.
      #   * IP-address hosts are rejected — an IP is never a tenant subdomain.
      #   * An IP's wildcard DNS name (sslip.io, nip.io: 172-31-16-185.sslip.io,
      #     172.31.16.185.nip.io) is the apex, as localhost is: what is left of
      #     it is the subdomain. PublicSuffix would take the IP's label as one.
      #
      # Options:
      #   excluded: subdomains that should resolve to nil (run untenanted).
      #             Defaults to %w[www]. Useful for reserved names like
      #             "www", "admin", "api".
      #   first_label_only: for nested subdomains, take only the leftmost label
      #             (acme.staging -> "acme"). Default true, matching the common
      #             "tenant is always the leftmost label" convention. Set false
      #             to use the full subdomain string (acme.staging -> "acme.staging").
      #   ip_dns: the wildcard DNS zones that name an IP (<ip>.<zone>, the IP's
      #             dots or dashes). Default %w[sslip.io nip.io]; [] turns it off.
      class Subdomain < Base
        DEFAULT_EXCLUDED = %w[www].freeze
        DEFAULT_IP_DNS = %w[sslip.io nip.io].freeze
        # An IPv4 address as a wildcard DNS name writes it: 172-31-16-185 or 172.31.16.185
        IP_LABELS = /\A(?:(?<sub>.+)\.)?\d{1,3}(?<sep>[.-])\d{1,3}\k<sep>\d{1,3}\k<sep>\d{1,3}\z/

        def initialize(excluded: DEFAULT_EXCLUDED, first_label_only: true, ip_dns: DEFAULT_IP_DNS)
          @excluded = Array(excluded).map(&:to_s).freeze
          @first_label_only = first_label_only
          @ip_dns = Array(ip_dns).map { |z| z.to_s.downcase.delete_prefix(".") }.freeze
        end

        def call(request)
          sub = extract_subdomain(request)
          return nil if sub.nil?

          sub = sub.split(".").first if @first_label_only
          return nil if @excluded.include?(sub)

          present_or_nil(sub)
        end

        private

        # Returns the subdomain portion of the host, or nil. Prefers PublicSuffix
        # for correct TLD handling; degrades to a host-minus-registered-domain
        # heuristic, and finally to ActionDispatch's own #subdomain.
        def extract_subdomain(request)
          host = request.host.to_s
          return nil if host.empty? || ip_host?(host)

          ip_name = ip_dns_name(host)
          return present_or_nil(ip_name[:sub]) if ip_name

          if public_suffix_available?
            # default_rule: nil: an unlisted TLD (*.localhost in dev) raises and takes the
            # fallback; with the default "*" rule it parsed as acme.localhost = no subdomain
            parsed = PublicSuffix.parse(host, ignore_private: true, default_rule: nil)
            present_or_nil(parsed.trd) # trd = "transit registrable domain" == subdomain(s)
          else
            fallback_subdomain(request, host)
          end
        rescue PublicSuffix::Error
          # Any parse failure on a non-public host (e.g. *.localhost in dev, or a
          # made-up internal TLD) — PublicSuffix::Error is the base class for
          # DomainInvalid/DomainNotAllowed and friends. Fall back so local
          # development still resolves tenants without a real TLD.
          fallback_subdomain(request, host)
        end

        # Without PublicSuffix, lean on ActionDispatch's #subdomain when present
        # (host apps configure tld_length for *.localhost — see development.rb),
        # otherwise treat everything left of the last two labels as the subdomain.
        def fallback_subdomain(request, host)
          # localhost is a one-label TLD (RFC 6761): acme.localhost is tenant acme, whatever
          # the app's tld_length
          return present_or_nil(host.delete_suffix(".localhost")) if host.end_with?(".localhost")

          if request.respond_to?(:subdomain)
            ad = request.subdomain.to_s
            return present_or_nil(ad) unless ad.empty?
          end

          labels = host.split(".")
          return nil if labels.length <= 2

          present_or_nil(labels[0...-2].join("."))
        end

        # The match when host is <subdomain.>?<ip>.<zone> for an ip_dns zone, else nil
        def ip_dns_name(host)
          host = host.downcase
          zone = @ip_dns.find { |z| host.end_with?(".#{z}") }
          zone && IP_LABELS.match(host.delete_suffix(".#{zone}"))
        end

        def ip_host?(host)
          !/\A\d{1,3}(?:\.\d{1,3}){3}\z/.match(host).nil? || host.include?(":") # IPv4 or IPv6
        end

        def public_suffix_available?
          return @public_suffix_available if defined?(@public_suffix_available)

          @public_suffix_available =
            begin
              require "public_suffix"
              true
            rescue LoadError
              false
            end
        end
      end
    end
  end
end
