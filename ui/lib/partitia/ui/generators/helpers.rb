require "partitia/support/generators/helpers"

module Partitia
  module Ui
    module Generators
      # What every installer of an engine with screens does the same way (partitia-ui's,
      # appwork's): the RubyUI components its screens render, copied into the host by RubyUI's
      # own generator, and the host's Tailwind (tailwindcss-rails 4) importing the engine's
      # sources. Includes partitia-support's helpers (exist?, read, left, print_left, ...).
      #
      #   include Partitia::Ui::Generators::Helpers
      #
      #   def ruby_ui_components = add_ruby_ui_components(%w[Badge Button], engine: "appwork:crm")
      #   def tailwind = add_tailwind_sources("appwork_crm", engine: "appwork-crm")
      module Helpers
        include Partitia::Support::Generators::Helpers

        TAILWIND_ENTRY = "app/assets/tailwind/application.css".freeze # tailwindcss-rails 4
        RUBY_UI_INITIALIZER = "config/initializers/ruby_ui.rb".freeze
        TAILWIND_IMPORT = /^@import\s+["']tailwindcss["'];?\s*$/

        private

        # The RubyUI components missing from app/components/ruby_ui, through ruby_ui:component.
        # Without RubyUI set up (partitia:ui:install does it), leaves that step instead, unless
        # `require_setup: false` (partitia-ui's own installer, which sets it up first).
        def add_ruby_ui_components(names, engine:, require_setup: true)
          if require_setup && !exist?(RUBY_UI_INITIALIZER)
            left << "RubyUI: bin/rails generate partitia:ui:install, then this generator again (it adds " \
                    "#{names.join(', ')} to app/components/ruby_ui)"
            return
          end

          missing = names.reject { |name| exist?("app/components/ruby_ui/#{name.underscore}") }
          if missing.empty?
            say_status :identical, "app/components/ruby_ui (#{names.join(', ')})", :blue
          else
            generate_ruby_ui_components(missing, engine: engine)
          end
        end

        # RubyUI's way: its generator copies each component's source into the app
        # (app/components/ruby_ui/<name>/). It writes under Rails.root, so it runs only when that
        # is where this generator writes (always, from bin/rails generate).
        def generate_ruby_ui_components(names, engine:)
          unless File.expand_path(destination_root) == Rails.root.to_s
            raise Thor::Error, "#{engine}:install: ruby_ui:component writes into Rails.root, not #{destination_root}"
          end

          require "generators/ruby_ui/component_generator"
          Rails::Generators.invoke("ruby_ui:component", names, behavior: :invoke)
        end

        # The host's Tailwind entry imports the engine's sources (tailwindcss-rails writes
        # app/assets/builds/tailwind/<engine_name>.css from the engine's engine.css). Returns
        # whether the entry exists; without it, leaves the step.
        def add_tailwind_sources(engine_name, label:, entry: TAILWIND_ENTRY)
          unless exist?(entry)
            left << "Tailwind: #{label}'s screens need the app's (tailwindcss-rails, as partitia-ui's do); " \
                    "then this generator again (it adds #{label}'s sources)"
            return false
          end

          import = tailwind_import(engine_name)
          if read(entry).include?(import)
            say_status :identical, "#{entry} (#{label}'s sources)", :blue
            return true
          end

          line = "\n/* #{label}'s classes (tailwindcss-rails writes this file from its engine.css) */\n#{import}\n"
          if read(entry).match?(TAILWIND_IMPORT)
            insert_into_file entry, line, after: TAILWIND_IMPORT
          else
            prepend_to_file entry, "#{line.lstrip}\n"
          end
          true
        end

        def tailwind_import(engine_name) = %(@import "../builds/tailwind/#{engine_name}";)

        # Build the host's Tailwind once its sources are in (tailwindcss-rails)
        def build_tailwind(entry: TAILWIND_ENTRY)
          return unless exist?(entry) && exist?("bin/rails") && locked?("tailwindcss-rails")

          rails_command "tailwindcss:build", abort_on_failure: false
        end
      end
    end
  end
end
