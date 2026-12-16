require "test_helper"

# Piece 6: Partitia::Iam::Current + Partitia::Iam::Authenticatable, driven through the dummy's
# ProbeController.
class AuthenticationTest < ActionDispatch::IntegrationTest
  test "treats a request with no session as anonymous" do
    get "/whoami"

    assert_equal "anonymous", response.body
  end

  test "resolves the principal from the session id" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "alice")
    post "/sign_in", params: { id: principal.id }

    get "/whoami"

    assert_equal "user:#{principal.id}", response.body
  end

  test "treats a stale session id as anonymous (never an error)" do
    post "/sign_in", params: { id: 999_999 }
    get "/whoami"

    assert_equal "anonymous", response.body
  end

  test "require_authentication halts an anonymous request with 401" do
    get "/protected"

    assert_response :unauthorized
  end

  test "require_authentication allows an authenticated request" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "alice")
    post "/sign_in", params: { id: principal.id }

    get "/protected"

    assert_response :ok
    assert_equal "ok", response.body
  end
end
