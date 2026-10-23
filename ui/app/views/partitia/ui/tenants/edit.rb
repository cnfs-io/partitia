module Partitia
  module Ui
    module Views
      module Tenants
        class Edit < Partitia::Ui::View
          def initialize(tenant:)
            @tenant = tenant
          end

          def view_template
            page_header(t("partitia_ui.tenants.edit.title"), description: @tenant.name)
            render Form.new(tenant: @tenant, action: partitia_ui.tenant_path(@tenant), method: :patch,
                            submit: t("partitia_ui.tenants.edit.submit"))
          end

          private

          def page_title = t("partitia_ui.tenants.edit.title")
        end
      end
    end
  end
end
