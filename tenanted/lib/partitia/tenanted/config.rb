require "partitia/support"

module Partitia
  module Tenanted
    # partitia-tenanted's settings. A Partitia::Support::Config subclass (anyway_config):
    # config/partitia_tenanted.yml → credentials.partitia_tenanted → ENV["PARTITIA_TENANTED_*"].
    #
    # on_tenant_destroy — what destroying a Tenant row does to its database:
    #   keep    (default) leave the file; each_tenant and db:migrate still list it
    #   archive move it to archive/ beside the tenant databases (Partitia::Tenanted.archive_tenant)
    #   delete  delete it (activerecord-tenanted's destroy_tenant)
    class Config < Partitia::Support::Config
      ON_TENANT_DESTROY = %w[keep archive delete].freeze

      config_name :partitia_tenanted

      attr_config on_tenant_destroy: "keep"
    end
  end
end
