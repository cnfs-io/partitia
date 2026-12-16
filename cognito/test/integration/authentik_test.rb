require "test_helper"
require "net/http"

# Live discovery against pcm's Authentik (`pcm up authentik`, port 9000).
# Skipped unless AUTHENTIK_ISSUER is set and that issuer answers; the rest of the
# suite stubs the IdP with WebMock and never needs it. Run with:
#
#   AUTHENTIK_ISSUER=http://localhost:9000/application/o/<slug>/ bin/test test/integration/authentik_test.rb
class AuthentikLiveTest < ActiveSupport::TestCase
  setup { WebMock.allow_net_connect! }
  teardown { WebMock.disable_net_connect! }

  def reachable?(issuer)
    uri = URI.join(issuer.end_with?("/") ? issuer : "#{issuer}/", ".well-known/openid-configuration")
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 1, read_timeout: 2) do |http|
      http.get(uri.request_uri).is_a?(Net::HTTPSuccess)
    end
  rescue StandardError
    false
  end

  test "discovers the OIDC configuration from a running Authentik" do
    issuer = ENV["AUTHENTIK_ISSUER"]
    skip "set AUTHENTIK_ISSUER to run against pcm's Authentik" if issuer.blank?
    skip "#{issuer} is not reachable (pcm up authentik?)" unless reachable?(issuer)

    provider = Partitia::Cognito::Providers::Authentik.new(
      issuer: issuer,
      client_id: ENV.fetch("AUTHENTIK_CLIENT_ID", "test")
    )
    discovery = provider.send(:discovery)

    %w[authorization_endpoint token_endpoint jwks_uri].each { |key| assert_includes discovery, key }
  end
end
