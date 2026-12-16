require "test_helper"

# Plan 004 WS2.8 (platform console) and WS2.9 (unknown-subdomain seam).
class PlatformPlaneIntegrationTest < ActionDispatch::IntegrationTest
  setup { wire_integration! }

  # The console's screens are partitia-ui's (ADR 0008); the guard seam and the
  # provisioning service they call are this gem's, proven here.
  test "the console denies anonymous, allows a logged-in App Admin, and provisions through the service" do
    provision_platform!(owner_email: "owner@platform.test")
    _admin, token = seed_app_admin!(email: "admin@platform.test")

    host! "example.com" # apex / bare domain

    get "/platform-console"

    assert_response :forbidden

    # App Admin authenticates AS the platform (reserved DB) via invite + token.
    oidc_login(host: "example.com", subject: "admin-sub", email: "admin@platform.test",
               link_token: token, mode: :platform)

    get "/platform-console"

    assert_response :ok

    assert_difference -> { Partitia::Tenanted::Tenant.count }, 1 do
      Partitia::Tenanted::Tenant.create!(name: "NewCo", subdomain: "newco", owner_email: "o@newco.test")
    end

    ApplicationRecord.with_tenant(handle_for("newco")) do
      assert_equal 1, Partitia::Iam::HumanPrincipal.where(root: true).count
    end
  end

  test "with_platform scope guard raises on a non-iam table and allows partitia_iam_ tables" do
    provision_platform!(owner_email: "owner@platform.test")
    ApplicationRecord.with_tenant(Partitia::Tenanted::RESERVED_HANDLE) do
      conn = ApplicationRecord.connection
      conn.create_table(:widgets, force: true) { |t| t.string :name } unless conn.table_exists?(:widgets)
    end

    error = assert_raises(Partitia::Tenanted::PlatformScopeViolation) do
      Partitia::Tenanted.with_platform { ApplicationRecord.connection.select_all("SELECT * FROM widgets") }
    end
    assert_match(/widgets/, error.message)

    assert_nothing_raised do
      Partitia::Tenanted.with_platform { Partitia::Iam::Principal.count }
    end
  end

  test "the reserved handle never resolves from a subdomain (stays untenanted, not the platform DB)" do
    provision_platform!(owner_email: "owner@platform.test")

    get "/probe", headers: { "HOST" => "#{Partitia::Tenanted::RESERVED_HANDLE}.example.com" }

    assert_response :ok
    assert_equal "probe: ", response.body # untenanted — never the reserved context
  end

  test "an unknown subdomain lands on the tenant-not-found seam" do
    get "/probe", headers: { "HOST" => "nope.example.com" }

    assert_response :not_found
  end
end
