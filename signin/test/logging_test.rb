require "test_helper"

# Plan 005 WS4: diagnostic logging is behavior, tested with a capturing backend
# (never stdout). Covers tag correctness (including the deeply-nested provider),
# level routing across all four levels, redaction of token/code/client_secret,
# block-form laziness, and the default-level silence contract. Reuses the
# existing WebMock OIDC harness — no container, no network.

# The provider layer.
class ProviderLoggingTest < ActiveSupport::TestCase
  include LogCapture

  setup { stub_oidc_discovery }

  # The regression guard: Partitia::Signin::Providers::Oidc is three namespaces
  # deep, yet component_tag collapses it to the flat gem tag. No
  # partitia/signin/providers tag can occur.
  test "tags a nested-provider line [partitia_signin]" do
    oidc_provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)

    assert_not_empty captured_log.messages
    captured_log.messages.each { |message| assert message.start_with?("[partitia_signin]"), message }
    assert_includes captured_log.joined, "discovery: fetching"
  end

  test "logs a discovery HTTP non-2xx at error (real fault)" do
    stub_request(:get, "#{OidcHelpers::ISSUER}/.well-known/openid-configuration").to_return(status: 500)

    assert_raises(Partitia::Signin::Providers::UnavailableError) do
      oidc_provider.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
    end

    assert_match(%r{http GET .+ -> 500}, captured_log.at(:error).join("\n"))
  end

  test "logs a verify failure at warn (expected security outcome, not error)" do
    token = id_token(nonce: "real-nonce")

    assert_raises(Partitia::Signin::Providers::VerificationError) do
      oidc_provider.verify(id_token: token, nonce: "different-nonce")
    end

    assert_includes captured_log.at(:warn).join("\n"), "verify failed"
    assert_empty captured_log.at(:error)
  end

  test "logs a discovery fetch at debug" do
    oidc_provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)

    assert_includes captured_log.at(:debug).join("\n"), "discovery: fetching"
  end

  test "never logs the id_token on a failed verify" do
    token = id_token(nonce: "real-nonce")

    begin
      oidc_provider.verify(id_token: token, nonce: "mismatch")
    rescue Partitia::Signin::Providers::VerificationError
      nil
    end

    assert_not_includes captured_log.joined, token
  end

  test "does not evaluate a debug block when the tag level is info" do
    Partitia::Support::Logging.levels["partitia_signin"] = :info
    logger = Partitia::Support::Logging.build_for("Partitia::Signin::Providers::Oidc")

    assert_nothing_raised { logger.debug { raise "block must not be evaluated at :info" } }
  end
end

# The controller + full callback flow.
class SessionsLoggingTest < ActionDispatch::IntegrationTest
  include LogCapture
  include BrokerFlow

  test "logs sign-in ok at info under [partitia_signin], id only" do
    Partitia::Signin.identity_resolver = ->(*) { FakeResult.new(true, FakePrincipal.new(4242), nil) }
    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    get "/auth/callback", params: { code: "auth-code", state: q["state"] }

    assert_includes captured_log.at(:info).join("\n"), "sign-in ok: principal id=4242"
    assert captured_log.tagged("partitia_signin").any? { |message| message.match?(/sign-in ok/) },
           captured_log.joined
  end

  test "logs a state mismatch at warn" do
    Partitia::Signin.identity_resolver = ->(*) { raise "resolver must not be called" }
    start_login

    get "/auth/callback", params: { code: "c", state: "wrong-state" }

    assert_includes captured_log.at(:warn).join("\n"), "callback: state mismatch"
  end

  test "never logs the id_token, code, or client_secret across the callback + exchange" do
    secret_sentinel = "sentinel-client-secret"
    Partitia::Signin.provider = Partitia::Signin::Providers::Oidc.new(
      issuer: OidcHelpers::ISSUER, client_id: OidcHelpers::CLIENT_ID, client_secret: secret_sentinel
    )
    Partitia::Signin.identity_resolver = ->(*) { FakeResult.new(true, FakePrincipal.new(1), nil) }

    q = start_login
    token = id_token(nonce: q["nonce"])
    stub_token_endpoint(id_token: token)

    get "/auth/callback", params: { code: "sentinel-auth-code", state: q["state"] }

    joined = captured_log.joined

    assert_not_includes joined, token
    assert_not_includes joined, "sentinel-auth-code"
    assert_not_includes joined, secret_sentinel
  end

  test "at :info a happy callback emits only the info ledger, no debug spam" do
    Partitia::Support::Logging.levels[:default] = :info
    Partitia::Signin.identity_resolver = ->(*) { FakeResult.new(true, FakePrincipal.new(7), nil) }
    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    get "/auth/callback", params: { code: "c", state: q["state"] }

    assert_empty captured_log.at(:debug)
    assert_equal [ "[partitia_signin] sign-in ok: principal id=7" ], captured_log.at(:info)
  end
end
