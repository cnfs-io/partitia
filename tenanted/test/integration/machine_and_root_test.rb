require "test_helper"

# Plan 004 WS2.6 (machine auth) and WS2.7 (root constraints + recovery).
class MachineAndRootIntegrationTest < ActionDispatch::IntegrationTest
  setup { wire_integration! }

  test "authenticates a machine credential only within its own tenant" do
    a = create_tenant!(subdomain: "aaa")
    b = create_tenant!(subdomain: "bbb")

    key_id = nil
    secret = nil
    ApplicationRecord.with_tenant(a.handle) do
      machine = Partitia::Iam::MachinePrincipal.create!(name: "worker")
      credential = machine.credentials.create!
      key_id = credential.access_key_id
      secret = credential.secret

      assert_equal machine, Partitia::Iam::Credential.authenticate(key_id, secret)
      # The account handle is the tenant handle, and it is embedded in the key id.
      assert_equal a.handle, Partitia::Iam.current_account_handle
      assert_includes key_id, a.handle
    end

    ApplicationRecord.with_tenant(b.handle) do
      assert_nil Partitia::Iam::Credential.authenticate(key_id, secret)
    end
  end

  test "enforces root constraints and supports lockout recovery" do
    tenant = create_tenant!(subdomain: "acme", owner_email: "root@acme.test")

    ApplicationRecord.with_tenant(tenant.handle) do
      root = Partitia::Iam::HumanPrincipal.find_by(root: true)

      assert_not Partitia::Iam::Credential.new(owner: root).valid?                    # root holds no keys
      assert_not Partitia::Iam::HumanPrincipal.new(name: "root2", root: true).valid?  # second root

      root.identity_links.create!(issuer: "https://idp.example", subject: "old-sub")
      new_token = Partitia::Iam::RootRecovery.reset!

      assert_empty root.reload.identity_links                                         # old links cleared
      assert_equal root, Partitia::Iam::HumanPrincipal.find_by_link_token(new_token) # new token works
    end
  end

  test "creates distinct principals for the same IdP identity across tenants (JIT)" do
    create_tenant!(subdomain: "aaa")
    create_tenant!(subdomain: "bbb")

    oidc_login(host: "aaa.example.com", subject: "shared-sub", email: "s@x.test", mode: :jit)
    oidc_login(host: "bbb.example.com", subject: "shared-sub", email: "s@x.test", mode: :jit)

    ApplicationRecord.with_tenant(handle_for("aaa")) do
      assert_equal 1, Partitia::Iam::IdentityLink.where(subject: "shared-sub").count
    end
    ApplicationRecord.with_tenant(handle_for("bbb")) do
      assert_equal 1, Partitia::Iam::IdentityLink.where(subject: "shared-sub").count
      # b's non-root population is exactly the one JIT end-user (isolation held).
      assert_equal 1, Partitia::Iam::HumanPrincipal.where(root: false).count
    end
  end
end
