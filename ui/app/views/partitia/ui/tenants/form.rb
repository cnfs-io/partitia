module Partitia
  module Ui
    module Views
      module Tenants
        # The tenant form (New and Edit): name, subdomain, owner email, with the model's
        # errors beside each field. A plain form, so it works with or without Turbo
        # (a failed save answers 422, as Turbo expects).
        class Form < Partitia::Ui::Component
          FIELDS = { name: :text, subdomain: :text, owner_email: :email }.freeze

          def initialize(tenant:, action:, method:, submit:)
            @tenant = tenant
            @action = action
            @method = method
            @submit = submit
          end

          def view_template
            Card(class: "max-w-2xl") do
              form_for_action(action: @action, method: @method, id: "tenant_form") do
                CardContent(class: "space-y-5 p-6") do
                  error_summary
                  FIELDS.each { |attribute, type| field(attribute, type) }
                end
                CardFooter(class: "flex justify-end gap-2 border-t border-border px-6 py-4") do
                  Link(href: cancel_path, variant: :ghost) { t("partitia_ui.tenants.cancel") }
                  Button(type: :submit) { @submit }
                end
              end
            end
          end

          private

          def error_summary
            return if @tenant.errors.empty?

            Alert(variant: :destructive, id: "error_explanation") do
              AlertTitle { t("partitia_ui.tenants.form.errors", count: @tenant.errors.count) }
              AlertDescription do
                ul(class: "mt-1 list-disc ps-5") { @tenant.errors.full_messages.each { |message| li { message } } }
              end
            end
          end

          def field(attribute, type)
            id = "tenant_#{attribute}"
            errors = @tenant.errors[attribute]
            div(class: "space-y-2") do
              label(for: id, class: "text-sm font-medium leading-none") { t("partitia_ui.tenants.attributes.#{attribute}") }
              Input(type: type, id: id, name: "tenant[#{attribute}]", value: @tenant.public_send(attribute),
                    aria_invalid: (errors.any? ? "true" : nil), class: (errors.any? ? "border-destructive" : nil))
              p(class: "text-sm text-destructive") { errors.to_sentence.upcase_first } if errors.any?
              hint(attribute)
            end
          end

          def hint(attribute)
            return unless attribute == :subdomain && @tenant.new_record?

            p(class: "text-xs text-muted-foreground") { t("partitia_ui.tenants.form.subdomain_hint") }
          end

          def cancel_path = @tenant.persisted? ? partitia_ui.tenant_path(@tenant) : partitia_ui.tenants_path
        end
      end
    end
  end
end
