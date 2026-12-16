require "test_helper"

# /login and /callback share the :sign_in limit (Partitia::Support::RateLimiting):
# 20 per client IP per minute by default. Past it, a 429 system page before any
# hook or IdP round trip.
class SessionsRateLimitTest < ActionDispatch::IntegrationTest
  setup do
    Partitia::Cognito.provider = oidc_provider
    stub_oidc_discovery
  end

  test "registers the :sign_in default" do
    assert_equal({ to: 20, within: 60 }, Partitia::Support::RateLimit.fetch(:sign_in))
  end

  test "answers 429 with the system page past the limit, across login and callback" do
    events = payloads_for("partitia_cognito.sessions_controller.rate_limited") do
      10.times { get "/auth/login" }
      10.times { get "/auth/callback", params: { state: "x", code: "y" } }

      assert_response :redirect

      get "/auth/login", headers: { "Accept" => "text/html" }
    end

    assert_response :too_many_requests
    assert_includes response.body, "<h1>Too many requests</h1>"
    assert_equal 1, events.size
    assert_equal({ limit: "sign_in", action: "new" }, events.first.slice(:limit, :action))
  end

  test "does not limit logout" do
    21.times { delete "/auth/logout" }

    assert_response :redirect
  end

  test "counts per client IP" do
    20.times { get "/auth/login" }

    get "/auth/login", env: { "REMOTE_ADDR" => "10.9.9.9" }

    assert_response :redirect
  end
end
