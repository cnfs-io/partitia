require "partitia/support"
require "turbo-rails"
require "stimulus-rails"
require "importmap-rails"
require "tailwindcss-rails"
require "phlex-rails"

module Partitia
  module Ui
    class Engine < ::Rails::Engine
      isolate_namespace Partitia::Ui

      # Register with partitia-support so app/components and app/views reach the host's
      # Tailwind sources (Partitia::Support.source_paths). ARCHITECTURE §3, Q6.
      Partitia::Support.plugins << self

      config.generators do |g|
        g.template_engine :tailwindcss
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
