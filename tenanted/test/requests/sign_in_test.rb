require "test_helper"

# D6: a sign-in lands in the database the Rack layer selected. Where it selected
# none (an unknown subdomain, the apex) tenanted's before_sign_in hook stops
# cognito's flow before any IdP round trip.
class SignInTest < ActionDispatch::IntegrationTest
  setup do
    wire_integration!
    Partitia::Tenanted.tenant_not_found_handler = ->(name) do
      flash[:unknown_tenant] = name
      redirect_to tenant_unknown_path
    end
  end

  test "is registered with partitia-cognito" do
    assert_includes Partitia::Cognito.before_sign_in, Partitia::Tenanted::SIGN_IN_NEEDS_DATABASE
  end

  test "sends an unknown subdomain to /tenant-unknown, not to the IdP" do
    host! "bogus.example.com"

    get "/auth/login"

    assert_redirected_to "http://bogus.example.com/tenant-unknown"

    follow_redirect!

    assert_response :not_found
    assert_includes response.body, "bogus"
    assert_includes response.body, 'href="http://example.com/"' # no root route needed
  end

  test "refuses the callback on an unknown subdomain (no 500)" do
    host! "bogus.example.com"

    get "/auth/callback", params: { code: "c", state: "s" }

    assert_redirected_to "http://bogus.example.com/tenant-unknown"
  end

  test "answers 404 on the apex, before the IdP, for login and callback" do
    host! "example.com"

    get "/auth/login"

    assert_response :not_found
    assert_includes response.body, "Sign in at your workspace&#39;s address"

    get "/auth/callback", params: { code: "c", state: "s" }

    assert_response :not_found
  end

  test "still starts a sign-in on a known tenant's subdomain" do
    create_tenant!(subdomain: "acme")
    host! "acme.example.com"

    get "/auth/login"

    assert response.location.start_with?("#{OidcHelpers::ISSUER}/authorize")
  end

  test "still lets the host's platform entry point (reserved database) through" do
    provision_platform!
    host! "example.com"

    get "/platform/login"
    follow_redirect!

    assert response.location.start_with?("#{OidcHelpers::ISSUER}/authorize")
  end
end
