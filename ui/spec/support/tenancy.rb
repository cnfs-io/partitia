# The dummy is a multi-tenant host. Every example starts with no Tenant rows, no
# tenant databases on disk and partitia-tenanted's slots at their defaults.
module TenancyHelpers
  def destroy_all_tenant_databases!
    ApplicationRecord.tenants.each do |tenant|
      ApplicationRecord.destroy_tenant(tenant)
    rescue StandardError
      nil
    end
    Dir[Rails.root.join("storage", "test", "*.sqlite3")].each { |f| File.delete(f) }
    ApplicationRecord.connection_handler.clear_all_connections!
  end
end

RSpec.configure do |config|
  config.include TenancyHelpers

  config.before do
    ApplicationRecord.current_tenant = nil
    destroy_all_tenant_databases!
    Partitia::Tenanted::Tenant.delete_all
    Partitia::Tenanted.after_provision.clear
    Partitia::Tenanted.platform_console_guard = nil
  end

  config.after do
    ApplicationRecord.current_tenant = nil
    destroy_all_tenant_databases!
  end
end
