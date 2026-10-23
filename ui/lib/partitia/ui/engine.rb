require "partitia/support"
require "phlex-rails"

module Partitia
  module Ui
    # partitia-ui ships no layout, no JavaScript and no Tailwind build (ADR 0008): its
    # screens render in the host's layout, the host's Tailwind compiles its classes
    # (app/assets/tailwind/partitia_ui/engine.css, imported by partitia:ui:install), and the
    # RubyUI components it uses are the host's (app/components/ruby_ui).
    class Engine < ::Rails::Engine
      isolate_namespace Partitia::Ui

      # Register with partitia-support (ARCHITECTURE §3, Q6).
      Partitia::Support.plugins << self

      # Screens are Phlex classes under app/views/partitia/ui, namespace
      # Partitia::Ui::Views (Rails autoloads app/views of no engine). Components
      # (the shell) are under app/components, autoloaded as usual: Partitia::Ui::Shell.
      initializer "partitia_ui.views" do
        Rails.autoloaders.main.push_dir(root.join("app/views/partitia/ui"), namespace: Partitia::Ui::Views)
      end

      # The navigation contract (ADR 0008 §4): partitia-ui's screens register in
      # support's registry like any engine's. The tenant console exists only with
      # partitia-tenanted (config/routes.rb draws it on the same condition). It is
      # guarded by Partitia::Tenanted.platform_console_guard when visited; a
      # visible_if comes with authorization.
      initializer "partitia_ui.navigation" do
        if defined?(Partitia::Tenanted)
          Partitia::Support.navigation.add(
            :main, :tenants,
            context: :platform,
            label: "partitia_ui.navigation.tenants",
            path: ->(view) { view.partitia_ui.tenants_path },
            icon: "building",
            order: 10
          )
        end
      end
    end
  end
end
