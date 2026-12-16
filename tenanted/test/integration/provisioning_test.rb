require "test_helper"

# Plan 004 WS2.1, WS2.5, and the WS1.2 global-DB invariant.
class ProvisioningIntegrationTest < ActionDispatch::IntegrationTest
  setup { wire_integration! }

  test "seeds one Account and one unclaimed root inside the tenant DB; its token comes from the bootstrap" do
    tenant = create_tenant!(subdomain: "acme", owner_email: "root@acme.test")

    ApplicationRecord.with_tenant(tenant.handle) do
      assert_nil Partitia::Iam::HumanPrincipal.find_by(root: true).link_token_digest
    end
    token = bootstrap_token_for("acme")

    ApplicationRecord.with_tenant(tenant.handle) do
      assert_equal 1, Partitia::Iam::Account.count
      assert_equal "Acme", Partitia::Iam::Account.instance.name

      roots = Partitia::Iam::HumanPrincipal.where(root: true)

      assert_equal 1, roots.count
      assert_equal "root@acme.test", roots.first.email
      assert_equal roots.first, Partitia::Iam::HumanPrincipal.find_by_link_token(token)
    end
  end

  test "isolates one tenant's identity from another's" do
    a = create_tenant!(subdomain: "aaa", owner_email: "a@x.test")
    b = create_tenant!(subdomain: "bbb", owner_email: "b@x.test")

    ApplicationRecord.with_tenant(a.handle) do
      assert_equal "a@x.test", Partitia::Iam::HumanPrincipal.find_by(root: true).email
    end
    ApplicationRecord.with_tenant(b.handle) do
      assert_equal "b@x.test", Partitia::Iam::HumanPrincipal.find_by(root: true).email
      assert_equal 1, Partitia::Iam::HumanPrincipal.count # only b's own root
    end
  end

  test "rolls the Tenant back when a provisioning hook fails" do
    Partitia::Tenanted.after_provision << ->(_) { raise "seed boom" }
    before_count = Partitia::Tenanted::Tenant.count

    error = assert_raises(RuntimeError) { create_tenant!(subdomain: "boom") }
    assert_match(/seed boom/, error.message)
    assert_equal before_count, Partitia::Tenanted::Tenant.count
  end

  test "keeps the global DB free of identity tables (ADR 0003 §4)" do
    tables = Partitia::Tenanted::GlobalRecord.connection.tables
      .reject { |t| t.start_with?("sqlite", "ar_internal", "schema_mig") }

    assert_equal [ "partitia_tenanted_tenants" ], tables
    assert_empty tables.grep(/\Apartitia_iam_/)
  end
end
