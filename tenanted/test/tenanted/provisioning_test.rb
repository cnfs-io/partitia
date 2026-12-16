require "test_helper"

# WS4: the after_provision hook registry and Tenant provisioning contract.
class Partitia::Tenanted::ProvisioningTest < ActiveSupport::TestCase
  test "runs a registered hook inside the new tenant's DB context with the Tenant as context" do
    seen = {}
    Partitia::Tenanted.after_provision << ->(context) do
      seen[:current_tenant] = ApplicationRecord.current_tenant
      seen[:name] = context.name
      seen[:owner_email] = context.owner_email
      # Prove we can actually reach the freshly created tenant DB from the
      # provisioning hook (WS4 spike caveat).
      seen[:query] = ApplicationRecord.connection.select_value("SELECT 1")
    end

    tenant = create_tenant!(subdomain: "acme", name: "Acme", owner_email: "owner@acme.test")

    assert_equal tenant.handle, seen[:current_tenant]
    assert_equal "Acme", seen[:name]
    assert_equal "owner@acme.test", seen[:owner_email]
    assert_equal 1, seen[:query]
  end

  test "runs hooks in registration order" do
    order = []
    Partitia::Tenanted.after_provision << ->(_) { order << :first }
    Partitia::Tenanted.after_provision << ->(_) { order << :second }

    create_tenant!(subdomain: "acme")

    assert_equal %i[first second], order
  end

  test "rolls back the Tenant and drops the tenant DB when a hook raises" do
    Partitia::Tenanted.after_provision << ->(_) { raise "seeding failed" }
    tenants_before = ApplicationRecord.tenants

    error = assert_raises(RuntimeError) { create_tenant!(subdomain: "boom") }
    assert_match(/seeding failed/, error.message)

    # The committed global row is destroyed again (the compensating delete)...
    assert_empty Partitia::Tenanted::Tenant.where(subdomain: "boom")
    # ...and no orphaned tenant database survives (cleanup_on_failure).
    assert_equal tenants_before.sort, ApplicationRecord.tenants.sort
  end

  test "provisions after the Tenant row commits, holding no global write transaction" do
    seen = {}
    Partitia::Tenanted.after_provision << ->(context) do
      seen[:transaction_open] = Partitia::Tenanted::GlobalRecord.connection.transaction_open?
      # Another connection writes to the global database while provisioning runs.
      # Inside the create transaction this would wait on SQLite's write lock (and
      # fail at the busy timeout), and the row would not be visible to it.
      seen[:updated] = Thread.new do
        Partitia::Tenanted::GlobalRecord.connection_pool.with_connection do
          Partitia::Tenanted::Tenant.where(id: context.id).update_all(name: "Renamed meanwhile")
        end
      end.value
    end

    tenant = create_tenant!(subdomain: "acme")

    assert_equal({ transaction_open: false, updated: 1 }, seen)
    assert_equal "Renamed meanwhile", tenant.reload.name
  end

  test "has the Tenant row committed while the hooks run, and removes it when one raises" do
    visible = nil
    Partitia::Tenanted.after_provision << ->(context) do
      visible = Thread.new do
        Partitia::Tenanted::GlobalRecord.connection_pool.with_connection do
          Partitia::Tenanted::Tenant.exists?(context.id)
        end
      end.value
      raise "seeding failed"
    end

    error = assert_raises(RuntimeError) { create_tenant!(subdomain: "boom") }
    assert_match(/seeding failed/, error.message)

    assert_same true, visible
    assert_same false, Partitia::Tenanted::Tenant.exists?(subdomain: "boom")
  end

  test "provisions with no hooks registered (empty registry is valid)" do
    assert_nothing_raised { create_tenant!(subdomain: "acme") }
    assert_same true, ApplicationRecord.tenant_exist?(Partitia::Tenanted::Tenant.last.handle)
  end
end
