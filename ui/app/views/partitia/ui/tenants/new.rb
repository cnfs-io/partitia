module Partitia
  module Ui
    module Views
      module Tenants
        # A new tenant. Saving provisions its database (tenanted's model).
        class New < Partitia::Ui::View
          def initialize(tenant:)
            @tenant = tenant
          end

          def view_template
            page_header(t("partitia_ui.tenants.new.title"), description: t("partitia_ui.tenants.new.description"))
            render Form.new(tenant: @tenant, action: partitia_ui.tenants_path, method: :post,
                            submit: t("partitia_ui.tenants.new.submit"))
          end

          private

          def page_title = t("partitia_ui.tenants.new.title")
        end
      end
    end
  end
end
