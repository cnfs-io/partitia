require "test_helper"

# Plan 004 WS2.2–2.4: bootstrap, invite-only, and JIT login end-to-end through
# the real broker → IAM seam, in a resolved tenant's database.
class AuthenticationIntegrationTest < ActionDispatch::IntegrationTest
  setup { wire_integration! }

  test "root bootstrap links the seeded root, grants /dashboard, and consumes the token" do
    create_tenant!(subdomain: "acme", owner_email: "root@acme.test")
    token = bootstrap_token_for("acme")

    oidc_login(host: "acme.example.com", subject: "root-sub", email: "root@acme.test", link_token: token)

    get "/dashboard"

    assert_response :ok
    assert response.body.start_with?("dashboard: ")

    ApplicationRecord.with_tenant(handle_for("acme")) do
      root = Partitia::Iam::HumanPrincipal.find_by(root: true)

      assert_equal [ [ OidcHelpers::ISSUER, "root-sub" ] ], root.identity_links.pluck(:issuer, :subject)
      assert_nil root.link_token_digest # consumed
    end
  end

  test "root bootstrap rejects a replay of the consumed bootstrap token" do
    create_tenant!(subdomain: "acme", owner_email: "root@acme.test")
    token = bootstrap_token_for("acme")
    oidc_login(host: "acme.example.com", subject: "root-sub", link_token: token)

    oidc_login(host: "acme.example.com", subject: "replayer", link_token: token)

    ApplicationRecord.with_tenant(handle_for("acme")) do
      assert_empty Partitia::Iam::IdentityLink.where(subject: "replayer")
    end
  end

  test "invite-only without a token fails an unknown identity and grants no session" do
    create_tenant!(subdomain: "acme")

    oidc_login(host: "acme.example.com", subject: "stranger", mode: :invite_only)

    get "/dashboard"

    assert_response :unauthorized
    ApplicationRecord.with_tenant(handle_for("acme")) do
      assert_empty Partitia::Iam::IdentityLink.where(subject: "stranger")
    end
  end

  test "end-user JIT creates a principal + link, and reuses it on repeat login" do
    create_tenant!(subdomain: "acme")

    oidc_login(host: "acme.example.com", subject: "enduser", email: "e@acme.test", mode: :jit)

    get "/dashboard"

    assert_response :ok

    first_id =
      ApplicationRecord.with_tenant(handle_for("acme")) do
        principal = Partitia::Iam::IdentityLink.find_by(subject: "enduser").principal

        assert_equal "e@acme.test", principal.email
        assert_equal 1, Partitia::Iam::HumanPrincipal.where(root: false).count
        principal.id
      end

    oidc_login(host: "acme.example.com", subject: "enduser", mode: :jit)

    ApplicationRecord.with_tenant(handle_for("acme")) do
      assert_equal 1, Partitia::Iam::IdentityLink.where(subject: "enduser").count
      assert_equal first_id, Partitia::Iam::IdentityLink.find_by(subject: "enduser").principal_id
    end
  end
end
