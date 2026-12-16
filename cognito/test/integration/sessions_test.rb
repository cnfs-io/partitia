require "test_helper"

class SessionsTest < ActionDispatch::IntegrationTest
  include BrokerFlow

  # --- GET /auth/login

  test "login redirects to the provider with state, nonce and PKCE (S256) params" do
    get "/auth/login"

    assert_response :redirect
    assert response.location.start_with?("#{OidcHelpers::ISSUER}/authorize"), response.location
    q = Rack::Utils.parse_query(URI(response.location).query)

    assert_predicate q["state"], :present?
    assert_predicate q["nonce"], :present?
    assert_predicate q["code_challenge"], :present?
    assert_equal "S256", q["code_challenge_method"]
  end

  # --- GET /auth/callback (happy path)

  test "callback resolves the assertion and establishes the session" do
    seen = {}
    Partitia::Cognito.identity_resolver = ->(assertion, policy, link_token) do
      seen[:policy] = policy
      seen[:link_token] = link_token
      seen[:subject] = assertion.subject
      FakeResult.new(true, FakePrincipal.new(4242), nil)
    end

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    get "/auth/callback", params: { code: "auth-code", state: q["state"] }

    assert_redirected_to "/home"
    assert_equal({ policy: :invite_only, subject: "idp-sub-1" }, seen.slice(:policy, :subject))
  end

  test "callback passes the stashed link_token and request-derived policy to the resolver" do
    Partitia::Cognito.policy_resolver = ->(_request) { :jit }
    captured = {}
    Partitia::Cognito.identity_resolver = ->(_assertion, policy, link_token) do
      captured[:policy] = policy
      captured[:link_token] = link_token
      FakeResult.new(true, FakePrincipal.new(1), nil)
    end

    q = start_login(link_token: "invite-123")
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    get "/auth/callback", params: { code: "c", state: q["state"] }

    assert_equal({ policy: :jit, link_token: "invite-123" }, captured)
  end

  # --- GET /auth/callback (rejections)

  test "callback rejects a mismatched state without calling the resolver or exchanging a code" do
    Partitia::Cognito.identity_resolver = ->(*) { raise "resolver must not be called" }
    start_login # establishes a real state in the session stash

    # No token endpoint stub: if the code were exchanged, WebMock would error.
    get "/auth/callback", params: { code: "c", state: "wrong-state" }
    follow_redirect!

    assert_includes response.body, I18n.t("partitia_cognito.sessions.failures.invalid_state")
  end

  test "callback on resolver failure sets no session and flashes the keyed reason" do
    Partitia::Cognito.identity_resolver = ->(*) { FakeResult.new(false, nil, "unknown_identity") }

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    get "/auth/callback", params: { code: "c", state: q["state"] }
    follow_redirect!

    assert_includes response.body, I18n.t("partitia_cognito.sessions.failures.unknown_identity")
  end

  test "callback lands a failure on after_failure_path when it is set (sign-out keeps its own)" do
    Partitia::Cognito.after_failure_path = "/me"
    Partitia::Cognito.identity_resolver = ->(*) { FakeResult.new(false, nil, "unknown_identity") }

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))
    get "/auth/callback", params: { code: "c", state: q["state"] }

    assert_redirected_to "/me"
    assert_equal I18n.t("partitia_cognito.sessions.failures.unknown_identity"), flash[:alert]
    delete "/auth/logout"

    assert_redirected_to "/home"
  end

  test "callback flashes a generic failure when verification fails (bad nonce), leaking nothing" do
    Partitia::Cognito.identity_resolver = ->(*) { raise "must not resolve" }

    q = start_login
    # Token carries a nonce that won't match the stash -> verification fails.
    stub_token_endpoint(id_token: id_token(nonce: "tampered"))
    get "/auth/callback", params: { code: "c", state: q["state"] }
    follow_redirect!

    assert_includes response.body, I18n.t("partitia_cognito.sessions.failures.verification_failed")
  end

  # --- DELETE /auth/logout

  test "logout drops the session and redirects to the sign-out path, saying so in the flash" do
    delete "/auth/logout"

    assert_redirected_to "/home"
    assert_equal I18n.t("partitia_cognito.sessions.signed_out"), flash[:notice]
  end

  # --- before_sign_in hooks

  test "before_sign_in runs before /auth/login and stops the flow when one redirects (no IdP round trip)" do
    seen = []
    Partitia::Cognito.before_sign_in << -> { seen << action_name }
    Partitia::Cognito.before_sign_in << -> { redirect_to "/elsewhere" }
    Partitia::Cognito.before_sign_in << -> { seen << :never }

    get "/auth/login"

    assert_redirected_to "/elsewhere"
    assert_equal [ "new" ], seen
    assert_nil session[Partitia::Cognito::SessionsController::SESSION_STASH]
  end

  test "before_sign_in runs before /auth/callback and can render instead of resolving" do
    Partitia::Cognito.identity_resolver = ->(*) { raise "not reached" }
    Partitia::Cognito.before_sign_in << -> { render plain: "no sign-in here", status: :not_found }

    get "/auth/callback", params: { code: "c", state: "s" }

    assert_response :not_found
    assert_equal "no sign-in here", response.body
  end

  test "before_sign_in lets the sign-in proceed when no hook halts" do
    Partitia::Cognito.before_sign_in << -> { }

    get "/auth/login"

    assert response.location.start_with?("#{OidcHelpers::ISSUER}/authorize"), response.location
  end
end
