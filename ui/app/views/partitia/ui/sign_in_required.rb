module Partitia
  module Ui
    module Views
      # A visitor an engine can't place (signed out, or the app's actor seam says no one):
      # the app's sign-in when it gives one. Partitia::Support::ActsForPrincipal's
      # require_principal renders it with 401.
      class SignInRequired < Partitia::Ui::View
        def initialize(sign_in_path: nil, page_title: nil)
          @sign_in_path = sign_in_path
          @page_title = page_title
        end

        def view_template
          Card(class: "max-w-md", data: { sign_in_required: true }) do
            CardHeader do
              CardTitle { t("partitia_ui.sign_in_required.title") }
              CardDescription { t("partitia_ui.sign_in_required.description") }
            end
            if @sign_in_path
              CardFooter do
                # The app's sign-in may leave for an identity provider: no Turbo
                Link(href: @sign_in_path, variant: :primary, data: { turbo: "false" }) { t("partitia_ui.sign_in_required.sign_in") }
              end
            end
          end
        end

        private

        def page_title = @page_title || t("partitia_ui.sign_in_required.title")
      end
    end
  end
end
