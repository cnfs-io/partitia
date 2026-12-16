require "test_helper"

# WS5: the reserved platform tenant, provision_platform!, with_platform and its
# scope guard, and enumeration hygiene.
class Partitia::Tenanted::PlatformTest < ActiveSupport::TestCase
  def reserved = Partitia::Tenanted::RESERVED_HANDLE

  def provision_platform
    Partitia::Tenanted.provision_platform!(owner_email: "ops@platform.test")
  end

  # Throwaway tables in the reserved DB to exercise both sides of the allowlist.
  # Created outside with_platform so the DDL itself isn't guarded.
  def create_scope_guard_tables
    ApplicationRecord.with_tenant(reserved) do
      conn = ApplicationRecord.connection
      conn.create_table(:widgets, force: true) { |t| t.string :name } unless conn.table_exists?(:widgets)
      conn.create_table(:partitia_iam_things, force: true) { |t| t.string :name } unless conn.table_exists?(:partitia_iam_things)
    end
  end

  test ".provision_platform! creates the reserved database and runs the after_provision registry" do
    context = nil
    Partitia::Tenanted.after_provision << ->(ctx) { context = { name: ctx.name, owner_email: ctx.owner_email } }

    provision_platform

    assert_same true, ApplicationRecord.tenant_exist?(reserved)
    assert_equal({ name: "Platform", owner_email: "ops@platform.test" }, context)
  end

  test ".provision_platform! is idempotent and does not re-run the registry on a second call" do
    runs = 0
    Partitia::Tenanted.after_provision << ->(_) { runs += 1 }

    provision_platform
    assert_nothing_raised { provision_platform }

    assert_equal 1, runs
  end

  test ".provision_platform! creates no Tenant row for the platform" do
    provision_platform

    assert_equal 0, Partitia::Tenanted::Tenant.count
  end

  test ".with_platform runs the block inside the reserved database context" do
    provision_platform
    seen = Partitia::Tenanted.with_platform { ApplicationRecord.current_tenant }

    assert_equal reserved, seen
  end

  test ".with_platform scope guard raises on a non-allowlisted table" do
    provision_platform
    create_scope_guard_tables

    error = assert_raises(Partitia::Tenanted::PlatformScopeViolation) do
      Partitia::Tenanted.with_platform { ApplicationRecord.connection.select_all("SELECT * FROM widgets") }
    end
    assert_match(/widgets/, error.message)
  end

  test ".with_platform scope guard allows an allowlisted partitia_iam_ table" do
    provision_platform
    create_scope_guard_tables

    assert_nothing_raised do
      Partitia::Tenanted.with_platform { ApplicationRecord.connection.select_all("SELECT * FROM partitia_iam_things") }
    end
  end

  test "Tenant rejects the reserved value as a handle and as a subdomain" do
    assert_not Partitia::Tenanted::Tenant.new(name: "X", subdomain: "x", owner_email: "x@x.test", handle: reserved).valid?
    assert_not Partitia::Tenanted::Tenant.new(name: "X", subdomain: reserved, owner_email: "x@x.test").valid?
  end

  test "enumeration excludes the reserved handle from tenant_handles and each_tenant" do
    provision_platform
    create_tenant!(subdomain: "acme")

    assert_includes ApplicationRecord.tenants, reserved
    assert_not_includes Partitia::Tenanted.tenant_handles, reserved

    visited = []
    Partitia::Tenanted.each_tenant { |handle| visited << handle }

    assert_not_includes visited, reserved
    assert_equal Partitia::Tenanted.tenant_handles, visited
  end
end
