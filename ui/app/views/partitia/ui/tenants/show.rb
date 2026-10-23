module Partitia
  module Ui
    module Views
      module Tenants
        # One tenant: its fields, its address, and edit and delete.
        class Show < Partitia::Ui::View
          def initialize(tenant:, url: nil)
            @tenant = tenant
            @url = url
          end

          def view_template
            page_header(@tenant.name, description: t("partitia_ui.tenants.show.description")) do
              Link(href: partitia_ui.tenants_path, variant: :ghost) { t("partitia_ui.tenants.back") }
              Link(href: partitia_ui.edit_tenant_path(@tenant), variant: :outline) { t("partitia_ui.tenants.edit_link") }
            end

            Card(id: dom_id(@tenant), class: "max-w-2xl") do
              CardContent(class: "p-6") do
                dl(class: "grid grid-cols-1 gap-x-6 gap-y-4 text-sm sm:grid-cols-[10rem_1fr]") do
                  field(:name) { @tenant.name }
                  field(:subdomain) { @tenant.subdomain }
                  field(:address) { @url ? a(href: @url, class: "underline decoration-border underline-offset-4 hover:decoration-foreground") { @url } : plain("-") }
                  field(:handle) { code(class: "rounded bg-muted px-1.5 py-0.5 font-mono text-xs") { @tenant.handle } }
                  field(:owner_email) { @tenant.owner_email }
                end
              end
              CardFooter(class: "flex border-t border-border px-6 py-4") do
                form_for_action(action: partitia_ui.tenant_path(@tenant), method: :delete,
                                data: { turbo_confirm: t("partitia_ui.tenants.destroy_confirm") }) do
                  Button(type: :submit, variant: :destructive, size: :sm) { t("partitia_ui.tenants.destroy") }
                end
              end
            end
          end

          private

          def page_title = @tenant.name

          def field(attribute, &value)
            dt(class: "font-medium text-muted-foreground") { t("partitia_ui.tenants.attributes.#{attribute}") }
            dd(id: "tenant_#{attribute}", &value)
          end
        end
      end
    end
  end
end
