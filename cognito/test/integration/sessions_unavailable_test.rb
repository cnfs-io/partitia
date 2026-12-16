require "test_helper"
require "tmpdir"

# When the IdP can't be reached (Authentik down, DNS, TLS, timeout, a non-200
# discovery), sign-in answers a plain 503 instead of a bare 500. Token
# verification failures keep their redirect-with-flash behavior.
class SessionsUnavailableTest < ActionDispatch::IntegrationTest
  include LogCapture

  DISCOVERY_URL = "#{OidcHelpers::ISSUER}/.well-known/openid-configuration".freeze
  MESSAGE = "Sign-in is unavailable: the identity provider can't be reached.".freeze

  setup do
    Partitia::Cognito.provider = oidc_provider
    Partitia::Cognito.after_sign_in_path = "/home"
    Partitia::Cognito.after_sign_out_path = "/home"
  end

  # --- GET /auth/login

  {
    "connection refused" => ->(stub) { stub.to_raise(Errno::ECONNREFUSED) },
    "a timeout" => ->(stub) { stub.to_timeout },
    "a DNS failure" => ->(stub) { stub.to_raise(SocketError.new("getaddrinfo: nodename nor servname provided")) },
    "an SSL error" => ->(stub) { stub.to_raise(OpenSSL::SSL::SSLError) },
    "a non-200 discovery response" => ->(stub) { stub.to_return(status: 502) }
  }.each do |failure, arrange|
    test "login answers 503 on #{failure}" do
      arrange.call(stub_request(:get, DISCOVERY_URL))

      get "/auth/login", headers: { "Accept" => "text/html" }

      assert_response :service_unavailable
      assert_equal "text/html", response.media_type
      assert_includes response.body, ERB::Util.html_escape(MESSAGE)
    end
  end

  test "login's 503 is a plain page: no layout, no stylesheet" do
    stub_request(:get, DISCOVERY_URL).to_raise(Errno::ECONNREFUSED)

    get "/auth/login", headers: { "Accept" => "text/html" }

    assert response.body.start_with?("<!DOCTYPE html>"), response.body
    assert_includes response.body, "<title>Sign-in unavailable</title>"
    assert_includes response.body, "<h1>Sign-in unavailable</h1>"
    [ "<link", "<script", "class=" ].each { |fragment| assert_not_includes response.body, fragment }
  end

  test "login renders the host's view at partitia/cognito/sign_in_unavailable, without a layout" do
    stub_request(:get, DISCOVERY_URL).to_raise(Errno::ECONNREFUSED)

    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, "partitia/cognito"))
      File.write(File.join(dir, "partitia/cognito/sign_in_unavailable.html.erb"), "<p>host: <%= title %>: <%= message %></p>")
      original = ActionController::Base.view_paths
      ActionController::Base.prepend_view_path(dir)
      get "/auth/login", headers: { "Accept" => "text/html" }
    ensure
      ActionController::Base.view_paths = original
    end

    assert_response :service_unavailable
    assert_equal "<p>host: Sign-in unavailable: #{ERB::Util.html_escape(MESSAGE)}</p>", response.body
  end

  test "login falls back to plain text for a non-HTML client" do
    stub_request(:get, DISCOVERY_URL).to_raise(Errno::ECONNREFUSED)

    get "/auth/login", headers: { "Accept" => "application/json" }

    assert_response :service_unavailable
    assert_equal "text/plain", response.media_type
    assert_equal MESSAGE, response.body
  end

  test "login logs a warning naming the issuer host, never a secret" do
    stub_request(:get, DISCOVERY_URL).to_raise(Errno::ECONNREFUSED)

    get "/auth/login"

    warns = captured_log.at(:warn).join("\n")

    assert_includes warns, "sign-in unavailable"
    assert_includes warns, "idp.example"
    assert_not_includes captured_log.joined, "secret"
  end

  test "login records outcome=idp_unavailable on the login_start event" do
    stub_request(:get, DISCOVERY_URL).to_raise(Errno::ECONNREFUSED)

    payloads = payloads_for("partitia_cognito.sessions_controller.login_start") { get "/auth/login" }

    assert_equal "idp_unavailable", payloads.first[:outcome]
  end

  # --- GET /auth/callback
  #
  # Login succeeds (discovery reachable), then the IdP goes away before the
  # callback's code exchange. The provider caches discovery, so the token
  # endpoint is what fails.

  def start_login
    Partitia::Cognito.identity_resolver = ->(*) { raise "must not resolve" }
    stub_oidc_discovery
    get "/auth/login"
    Rack::Utils.parse_query(URI(response.location).query)
  end

  test "callback answers 503 when the token endpoint refuses the connection" do
    q = start_login
    stub_request(:post, "#{OidcHelpers::ISSUER}/token").to_raise(Errno::ECONNREFUSED)

    payloads = payloads_for("partitia_cognito.sessions_controller.callback") do
      get "/auth/callback", params: { code: "c", state: q["state"] }
    end

    assert_response :service_unavailable
    assert_includes response.body, ERB::Util.html_escape(MESSAGE)
    assert_equal "idp_unavailable", payloads.first[:outcome]
  end

  test "callback answers 503 when the JWKS can't be fetched during verification" do
    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))
    stub_request(:get, "#{OidcHelpers::ISSUER}/jwks").to_raise(Errno::ECONNREFUSED)

    get "/auth/callback", params: { code: "c", state: q["state"] }

    assert_response :service_unavailable
  end

  test "callback still redirects with a flash when verification fails (not swallowed into a 503)" do
    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: "tampered"))

    get "/auth/callback", params: { code: "c", state: q["state"] }

    assert_redirected_to "/home"
  end
end
