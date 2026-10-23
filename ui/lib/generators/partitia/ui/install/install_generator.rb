require "rails/generators/base"

module Partitia
  module Ui
    module Generators
      # Wires partitia-ui into a host app:
      #
      #   bin/rails generate partitia:ui:install
      #
      # A stub until D9 (Phlex/RubyUI setup, the design tokens, Tailwind @source,
      # the shell): today it only mounts the engine, which draws partitia-ui's
      # screens (the tenant console, with partitia-tenanted) under MOUNT_PATH.
      #
      # Idempotent: a second run changes nothing and asks nothing.
      class InstallGenerator < Rails::Generators::Base
        ROUTES = "config/routes.rb".freeze
        MOUNT_PATH = "/console".freeze

        desc "Mount partitia-ui's screens (#{MOUNT_PATH}). A stub until D9 adds the shell and tokens."

        def mount_engine
          path = File.join(destination_root, ROUTES)
          if File.exist?(path) && File.read(path).match?(/mount\s+Partitia::Ui::Engine\b/)
            say_status :skip, "#{ROUTES} already mounts Partitia::Ui::Engine", :yellow
          else
            route %(mount Partitia::Ui::Engine => "#{MOUNT_PATH}")
          end
        end

        def show_post_install_message
          say <<~MSG, :green

            partitia-ui is mounted at #{MOUNT_PATH}.

            Entry points:
              #{MOUNT_PATH}/tenants   the tenant console (with partitia-tenanted; behind
                                 Partitia::Tenanted.platform_console_guard, 403 until set)

            Its screens render in your layout (app/views/layouts/application.html.erb)
            and register in Partitia::Support.navigation for the shell (D9).
          MSG
        end
      end
    end
  end
end
