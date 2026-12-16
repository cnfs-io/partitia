# Tenanted-lifecycle helpers for tests that touch real tenant databases.
#
# activerecord-tenanted's Minitest genesis integration creates one default tenant;
# these tests provision and tear down tenant databases themselves. Every test starts from
# a clean slate: no Tenant rows, no tenant DBs on disk, and all Partitia::Tenanted
# inversion slots reset to their defaults.
module TenancyHelpers
  # Create a registered tenant. Triggers provisioning (create_tenant + the
  # after_provision registry) via Tenant#after_create_commit.
  def create_tenant!(subdomain:, name: subdomain.capitalize, owner_email: "owner@#{subdomain}.test")
    Partitia::Tenanted::Tenant.create!(name: name, subdomain: subdomain, owner_email: owner_email)
  end

  # Destroy every tenant database file on disk (real tenants + the reserved
  # platform DB), swallowing errors so teardown is never the thing that fails.
  # Then PHYSICALLY remove any remaining per-tenant SQLite files: destroy_tenant
  # only sees "ready" tenants, but a crashed/partial provision can leave a file
  # that database_exist? still sees — and because the reserved handle is fixed
  # ("platform"), such a leftover would be silently reused and re-seeded.
  def destroy_all_tenant_databases!
    # Always include the reserved handle: its DB name is FIXED, so a cached
    # connection pool for it survives file deletion and would be reused against a
    # stale inode. destroy_tenant removes the pool (random-handle tenants get a
    # fresh pool each time, so only the fixed reserved handle needs this).
    handles = (ApplicationRecord.tenants + [ Partitia::Tenanted::RESERVED_HANDLE ]).uniq
    handles.each do |tenant|
      ApplicationRecord.destroy_tenant(tenant)
    rescue StandardError
      nil
    end
    Dir[Rails.root.join("storage", "test", "*.sqlite3")].each { |f| File.delete(f) rescue nil }
    # Flush any pooled connection still bound to a now-deleted tenant DB file
    # (destroy_tenant doesn't evict activerecord-tenanted's LRU pool cache; a
    # stale pool for the fixed reserved handle would otherwise be reused against
    # the deleted inode).
    ApplicationRecord.connection_handler.clear_all_connections! rescue nil
  end

  # Reset the module-level inversion slots so no test leaks configuration
  # into the next (order is randomized).
  def reset_partitia_tenanted_slots!
    Partitia::Tenanted.after_provision.clear
    Partitia::Tenanted.tenant_not_found_handler = nil
    Partitia::Tenanted.platform_console_guard = nil
    Partitia::Tenanted.platform_table_prefixes = nil
    Partitia::Tenanted.tenant_resolver = nil
  end
end

# Start every run from a clean slate: physically remove any per-tenant SQLite
# files left by a previous (possibly crashed) run, so a stale DB file whose handle
# a new tenant happens to regenerate is never silently reused
# (create_tenant(if_not_exists: true)) and appear pre-seeded. The global DB
# (storage/test.sqlite3) is left intact.
Dir[Rails.root.join("storage", "test", "*.sqlite3")].each { |f| File.delete(f) }

class ActiveSupport::TestCase
  include TenancyHelpers

  # Multi-database tenanted setup: transactional tests would wrap the global DB
  # in a transaction invisible to the separate tenant-DB connections, so cleanup
  # is explicit.
  self.use_transactional_tests = false

  setup do
    ApplicationRecord.current_tenant = nil
    destroy_all_tenant_databases!
    Partitia::Tenanted::Tenant.delete_all
    reset_partitia_tenanted_slots!
  end

  teardown do
    ApplicationRecord.current_tenant = nil
    destroy_all_tenant_databases!
    reset_partitia_tenanted_slots!
  end
end

class ActionDispatch::IntegrationTest
  # activerecord-tenanted's test integration points every session at its default
  # tenant's host; these tests choose their hosts, from Rails' usual default.
  setup { host! "www.example.com" }
end
