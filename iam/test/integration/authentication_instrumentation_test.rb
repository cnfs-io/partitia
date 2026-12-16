require "test_helper"

# §3: the Partitia::Iam::Authenticatable concern is a mixin, so its notifications must be
# composed under the gem's own component (partitia_iam.authenticatable.*) rather than
# the host controller's class. Asserted over the real request flow.
class AuthenticationInstrumentationTest < ActionDispatch::IntegrationTest
  include NotificationPayloads

  test "emits partitia_iam.authenticatable.authenticate_request with authenticated=false when anonymous" do
    payloads = payloads_for("partitia_iam.authenticatable.authenticate_request") { get "/whoami" }

    assert_includes_pairs({ authenticated: false }, payloads.first)
  end

  test "records authenticated=true once a principal is in the session" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "alice")
    post "/sign_in", params: { id: principal.id }

    payloads = payloads_for("partitia_iam.authenticatable.authenticate_request") { get "/whoami" }

    assert_includes_pairs({ authenticated: true }, payloads.first)
  end

  test "records outcome=denied on the authz gate for an anonymous request" do
    payloads = payloads_for("partitia_iam.authenticatable.authz_gate") { get "/protected" }

    assert_response :unauthorized
    assert_includes_pairs({ outcome: "denied" }, payloads.first)
  end

  test "records outcome=allowed on the authz gate for an authenticated request" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "alice")
    post "/sign_in", params: { id: principal.id }

    payloads = payloads_for("partitia_iam.authenticatable.authz_gate") { get "/protected" }

    assert_response :ok
    assert_includes_pairs({ outcome: "allowed" }, payloads.first)
  end
end
