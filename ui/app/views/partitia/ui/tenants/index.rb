module Partitia
  module Ui
    module Views
      module Tenants
        # The tenant registry: every tenant, where it is served, and its owner.
        class Index < Partitia::Ui::View
          # tenants: Partitia::Tenanted::Tenant records; urls: tenant id => its address.
          def initialize(tenants:, urls: {})
            @tenants = tenants
            @urls = urls
          end

          def view_template
            page_header(t("partitia_ui.tenants.index.title"), description: t("partitia_ui.tenants.index.description")) do
              Link(href: partitia_ui.new_tenant_path, variant: :primary, data: { action_name: "new-tenant" }) { t("partitia_ui.tenants.index.new") }
            end

            @tenants.empty? ? empty_state : tenant_table
          end

          private

          def page_title = t("partitia_ui.tenants.index.title")

          def tenant_table
            div(class: "overflow-hidden rounded-xl border border-border bg-background shadow-sm") do
              Table(class: "[&_td]:px-4 [&_th]:px-4") do
                TableHeader do
                  TableRow do
                    TableHead { t("partitia_ui.tenants.attributes.name") }
                    TableHead { t("partitia_ui.tenants.attributes.address") }
                    TableHead(class: "hidden md:table-cell") { t("partitia_ui.tenants.attributes.owner_email") }
                    TableHead(class: "text-right") { span(class: "sr-only") { t("partitia_ui.tenants.actions") } }
                  end
                end
                TableBody do
                  @tenants.each { |tenant| tenant_row(tenant) }
                end
              end
            end
          end

          def tenant_row(tenant)
            TableRow(id: dom_id(tenant)) do
              TableCell(class: "font-medium") do
                a(href: partitia_ui.tenant_path(tenant), class: "hover:underline") { tenant.name }
              end
              TableCell do
                if (url = @urls[tenant.id])
                  a(href: url, class: "font-mono text-xs text-muted-foreground hover:text-foreground hover:underline") { url.sub(%r{\Ahttps?://}, "") }
                else
                  Badge(variant: :outline) { tenant.subdomain }
                end
              end
              TableCell(class: "hidden text-muted-foreground md:table-cell") { tenant.owner_email }
              TableCell(class: "text-right") do
                div(class: "flex justify-end gap-1") do
                  Link(href: partitia_ui.tenant_path(tenant), variant: :ghost, size: :sm) { t("partitia_ui.tenants.show_link") }
                  Link(href: partitia_ui.edit_tenant_path(tenant), variant: :ghost, size: :sm) { t("partitia_ui.tenants.edit_link") }
                end
              end
            end
          end

          def empty_state
            Card(class: "p-10 text-center") do
              Heading(level: 3, class: "mb-1") { t("partitia_ui.tenants.index.empty_title") }
              Text(size: "2", weight: "muted", class: "mb-4") { t("partitia_ui.tenants.index.empty") }
              Link(href: partitia_ui.new_tenant_path, variant: :primary) { t("partitia_ui.tenants.index.new") }
            end
          end
        end
      end
    end
  end
end
