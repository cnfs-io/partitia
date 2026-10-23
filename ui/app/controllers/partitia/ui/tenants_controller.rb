module Partitia
  module Ui
    # The tenant console: global-admin CRUD for partitia-tenanted's tenant registry,
    # served on the bare domain (ADR 0008: moved from partitia-tenanted). A thin
    # controller over tenanted's model and services, rendering Phlex screens
    # (Partitia::Ui::Views::Tenants::*); drawn only when partitia-tenanted is loaded
    # (config/routes.rb).
    #
    # Inherits the host's ApplicationController, so it renders in the host's
    # layout (the shell, in an app cnfs new made) and runs the host's filters
    # (tenanted's TenantResolution among them).
    class TenantsController < ::ApplicationController
      # The seed of the platform console (ADR 0003 §7): the tenant registry CRUD
      # is a platform-plane operation, so every action runs behind the platform
      # console guard. The guard is a host-configured callable run in controller
      # context; it defaults to DENY, so an unconfigured console is a closed one.
      before_action :guard_platform_console
      before_action :set_tenant, only: %i[ show edit update destroy ]

      def index
        tenants = Partitia::Tenanted::Tenant.order(:name).to_a
        render Views::Tenants::Index.new(tenants: tenants, urls: tenants.to_h { |tenant| [ tenant.id, tenant_url_for(tenant) ] })
      end

      def show
        render Views::Tenants::Show.new(tenant: @tenant, url: tenant_url_for(@tenant))
      end

      def new
        render Views::Tenants::New.new(tenant: Partitia::Tenanted::Tenant.new)
      end

      def edit
        render Views::Tenants::Edit.new(tenant: @tenant)
      end

      def create
        @tenant = Partitia::Tenanted::Tenant.new(tenant_params)

        respond_to do |format|
          if @tenant.save
            format.html { redirect_to @tenant, notice: t("partitia_ui.tenants.notices.created") }
            format.json { render json: @tenant, status: :created, location: @tenant }
          else
            format.html { render Views::Tenants::New.new(tenant: @tenant), status: :unprocessable_content }
            format.json { render json: @tenant.errors, status: :unprocessable_content }
          end
        end
      end

      def update
        respond_to do |format|
          if @tenant.update(tenant_params)
            format.html { redirect_to @tenant, notice: t("partitia_ui.tenants.notices.updated"), status: :see_other }
            format.json { render json: @tenant, status: :ok, location: @tenant }
          else
            format.html { render Views::Tenants::Edit.new(tenant: @tenant), status: :unprocessable_content }
            format.json { render json: @tenant.errors, status: :unprocessable_content }
          end
        end
      end

      def destroy
        @tenant.destroy!

        respond_to do |format|
          format.html { redirect_to tenants_path, notice: t("partitia_ui.tenants.notices.destroyed"), status: :see_other }
          format.json { head :no_content }
        end
      end

      private

      def set_tenant
        @tenant = Partitia::Tenanted::Tenant.find(params.expect(:id))
      end

      # Where a tenant is served: its subdomain on this host (the console runs on the
      # apex). The scheme and port are the request's.
      def tenant_url_for(tenant)
        port = request.port == request.standard_port ? "" : ":#{request.port}"
        "#{request.scheme}://#{tenant.subdomain}.#{request.domain}#{port}"
      end

      def tenant_params
        params.expect(tenant: [ :name, :subdomain, :owner_email ])
      end

      # Run the configured platform console guard in this controller's context so
      # it can redirect_to/render/head as it decides. Rendering or redirecting
      # halts the action; doing nothing lets it proceed. The default guard denies
      # with 403 (see Partitia::Tenanted::DEFAULT_CONSOLE_GUARD).
      def guard_platform_console
        instance_exec(&Partitia::Tenanted.platform_console_guard)
      end
    end
  end
end
