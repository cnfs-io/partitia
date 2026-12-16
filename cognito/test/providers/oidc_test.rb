require "test_helper"

class Partitia::Cognito::Providers::OidcTest < ActiveSupport::TestCase
  VerificationError = Partitia::Cognito::Providers::VerificationError
  UnavailableError = Partitia::Cognito::Providers::UnavailableError
  DISCOVERY_URL = "#{OidcHelpers::ISSUER}/.well-known/openid-configuration".freeze

  setup do
    stub_oidc_discovery
    @provider = oidc_provider
  end

  attr_reader :provider

  # --- #verify

  test "verify returns an Assertion with the expected fields for a valid token" do
    assertion = provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)

    assert_kind_of Partitia::Cognito::Assertion, assertion
    assert_equal OidcHelpers::ISSUER, assertion.issuer
    assert_equal "idp-sub-1", assertion.subject
    assert_equal "user@example.com", assertion.email
    assert_same true, assertion.email_verified
    assert_equal "Test User", assertion.name
    assert_equal OidcHelpers::CLIENT_ID, assertion.claims["aud"]
  end

  test "verify rejects a bad signature (token signed by a different key)" do
    token = id_token(key: OpenSSL::PKey::RSA.generate(2048))
    assert_raises(VerificationError) { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
  end

  test "verify rejects an expired token" do
    token = id_token(exp: Time.now.to_i - 60)
    assert_raises(VerificationError) { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
  end

  test "verify rejects a wrong issuer" do
    token = id_token(iss: "https://evil.example")
    assert_raises(VerificationError) { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
  end

  test "verify matches the issuer exactly as configured, trailing slash and all (Authentik's)" do
    slashed = oidc_provider(issuer: "#{OidcHelpers::ISSUER}/")
    token = id_token(iss: "#{OidcHelpers::ISSUER}/")

    assert_equal "#{OidcHelpers::ISSUER}/", slashed.verify(id_token: token, nonce: OidcHelpers::NONCE).issuer

    assert_raises(VerificationError) { slashed.verify(id_token: id_token, nonce: OidcHelpers::NONCE) }
  end

  test "verify rejects a wrong audience" do
    token = id_token(aud: "someone-else")
    assert_raises(VerificationError) { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
  end

  test "verify rejects a mismatched nonce" do
    assert_raises(VerificationError) { provider.verify(id_token: id_token, nonce: "different-nonce") }
  end

  test "verify rejects a missing nonce claim" do
    token = id_token(nonce: nil)
    assert_raises(VerificationError) { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
  end

  test "verify rejects a malformed token" do
    assert_raises(VerificationError) { provider.verify(id_token: "not.a.jwt", nonce: OidcHelpers::NONCE) }
  end

  test "verify refetches the JWKS when the kid is unknown, then verifies" do
    # First JWKS response lacks the signing kid; the second (after refetch) has it.
    empty = { "keys" => [] }
    stub_request(:get, "#{OidcHelpers::ISSUER}/jwks")
      .to_return(
        { status: 200, headers: { "Content-Type" => "application/json" }, body: empty.to_json },
        { status: 200, headers: { "Content-Type" => "application/json" }, body: jwks.to_json }
      )

    assert_equal "idp-sub-1", provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE).subject
  end

  # --- #authorization_url

  test "authorization_url builds an auth-code + PKCE (S256) URL with state and nonce" do
    url = provider.authorization_url(
      redirect_uri: "https://host/auth/callback",
      state: "st", nonce: "no", code_challenge: "cc"
    )
    query = Rack::Utils.parse_query(URI(url).query)

    assert url.start_with?("#{OidcHelpers::ISSUER}/authorize"), url
    expected = {
      "response_type" => "code",
      "client_id" => OidcHelpers::CLIENT_ID,
      "state" => "st",
      "nonce" => "no",
      "code_challenge" => "cc",
      "code_challenge_method" => "S256"
    }

    assert_equal expected, query.slice(*expected.keys)
  end

  # --- HTTP to the IdP

  # Records each Net::HTTP.start call's (host, port, options), then calls through.
  def recording_http_starts
    calls = []
    original = Net::HTTP.method(:start)
    recorder = lambda do |*args, &block|
      calls << args
      original.call(*args, &block)
    end
    Net::HTTP.stub(:start, recorder) { yield }
    calls
  end

  test "sets the configured open and read timeouts on every call" do
    calls = recording_http_starts do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE) # discovery + JWKS
    end

    assert_equal 2, calls.size
    calls.each do |host, port, options|
      assert_equal [ "idp.example", 443 ], [ host, port ]
      assert_equal({ use_ssl: true, open_timeout: 3.0, read_timeout: 5.0 },
                   options.slice(:use_ssl, :open_timeout, :read_timeout))
    end
  end

  test "takes the timeouts from the provider's arguments" do
    custom = Partitia::Cognito::Providers::Oidc.new(issuer: OidcHelpers::ISSUER, client_id: OidcHelpers::CLIENT_ID,
                                                     open_timeout: 1, read_timeout: 2)
    calls = recording_http_starts do
      custom.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
    end

    assert_equal 1, calls.size
    host, port, options = calls.first

    assert_equal [ "idp.example", 443 ], [ host, port ]
    assert_equal({ open_timeout: 1.0, read_timeout: 2.0 }, options.slice(:open_timeout, :read_timeout))
  end

  test "posts the token request as a form" do
    stub = stub_token_endpoint(id_token: "t").with(body: hash_including("code" => "abc", "code_verifier" => "v"))

    result = provider.exchange_code(code: "abc", redirect_uri: "https://h/cb", code_verifier: "v")

    assert_equal "t", result["id_token"]
    assert_requested stub
  end

  { "an open timeout" => Net::OpenTimeout, "a read timeout" => Net::ReadTimeout }.each do |what, error|
    test "maps #{what} to UnavailableError" do
      stub_request(:get, DISCOVERY_URL).to_raise(error)

      raised = assert_raises(UnavailableError) do
        provider.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
      end
      assert_match(/idp\.example unreachable \(#{error}\)/, raised.message)
    end
  end

  # --- discovery and JWKS cache

  def authorize(with = provider)
    with.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
  end

  test "shares discovery across provider instances (Rails.cache), then refetches after discovery_ttl" do
    authorize
    authorize(oidc_provider)

    assert_requested :get, DISCOVERY_URL, times: 1

    travel(3601.seconds) { authorize }

    assert_requested :get, DISCOVERY_URL, times: 2
  end

  test "honours a configured discovery_ttl" do
    short = Partitia::Cognito::Providers::Oidc.new(issuer: OidcHelpers::ISSUER, client_id: OidcHelpers::CLIENT_ID,
                                                    discovery_ttl: 60)
    authorize(short)
    travel(61.seconds) { authorize(short) }

    assert_requested :get, DISCOVERY_URL, times: 2
  end

  test "caches the JWKS, and refetches it at once on an unknown kid" do
    provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
    provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)

    assert_requested :get, "#{OidcHelpers::ISSUER}/jwks", times: 1

    rotated = OpenSSL::PKey::RSA.generate(2048)
    stub_request(:get, "#{OidcHelpers::ISSUER}/jwks")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: jwks(key: rotated, kid: "rotated").to_json)

    assertion = provider.verify(id_token: id_token(key: rotated, kid: "rotated"), nonce: OidcHelpers::NONCE)

    assert_equal "idp-sub-1", assertion.subject
  end
end
