require "rails/generators/base"

module Partitia
  module Ui
    module Generators
      # Wires partitia-ui into a host app (ADR 0008; partitia-ui's README):
      #
      #   bin/rails generate partitia:ui:install
      #
      # 1. mounts the engine at /console (its screens: the tenant console, with
      #    partitia-tenanted);
      # 2. the Phlex setup, from fudge's (config/initializers/phlex.rb, Components::Base,
      #    Views::Base: top-level namespaces, ARCHITECTURE Q4) and RubyUI's
      #    (config/initializers/ruby_ui.rb, RubyUI::Base);
      # 3. the RubyUI components partitia-ui's screens use, copied into
      #    app/components/ruby_ui by RubyUI's own generator (ruby_ui:component), which also
      #    writes their Stimulus controllers into app/javascript/controllers/ruby_ui (and pins
      #    their packages);
      # 4. partitia-ui's own Stimulus controllers (list filters that apply on change), into
      #    app/javascript/controllers/partitia_ui the same way;
      # 5. config/initializers/partitia_ui.rb, the shell's seams (commented);
      # 6. the app's Tailwind (tailwindcss-rails 4): an @import of partitia-ui's sources
      #    (app/assets/tailwind/partitia_ui/engine.css, through tailwindcss-rails' engines
      #    support) and the design-token block (shadcn's names, fudge's values);
      # 7. prints what is left: Tailwind or Stimulus when the app has none, the layout when it
      #    doesn't render Partitia::Ui::Shell.
      #
      # Engines ship no JavaScript (ADR 0008): the controllers are the app's files, like the
      # components. It sets up no JavaScript tooling (the app's Stimulus loads them: importmap's
      # eagerLoadControllersFrom, or the manifest a bundler app updates) and leaves the app's
      # layout alone (cnfs new writes it on the shell).
      #
      # Idempotent: every write is guarded (a file that exists is kept, a line that is
      # there is not added again); a second run changes nothing and asks nothing.
      class InstallGenerator < Rails::Generators::Base
        source_root File.expand_path("templates", __dir__)

        ROUTES = "config/routes.rb".freeze
        MOUNT_PATH = "/console".freeze

        # What partitia-ui's screens and shell render (RubyUI's names, for ruby_ui:component).
        # DataTable brings its own (Checkbox, DropdownMenu, Pagination) and its controllers;
        # Form brings ruby-ui--form-field, which Input and NativeSelect wire to.
        RUBY_UI_COMPONENTS = %w[Alert Badge Button Card DataTable Form Input Link NativeSelect Table Typography].freeze

        # partitia-ui's own Stimulus controllers: templates/javascript/<file> ->
        # app/javascript/controllers/partitia_ui/<file> (identifier partitia-ui--<name>)
        CONTROLLERS = %w[list_filters_controller.js].freeze
        CONTROLLERS_DIR = "app/javascript/controllers".freeze
        STIMULUS_APPLICATION = "#{CONTROLLERS_DIR}/application.js".freeze # stimulus:install's

        TAILWIND_ENTRY = "app/assets/tailwind/application.css".freeze # tailwindcss-rails 4
        CSSBUNDLING_ENTRY = "app/assets/stylesheets/application.tailwind.css".freeze
        SOURCES_IMPORT = %(@import "../builds/tailwind/partitia_ui";).freeze
        TOKENS_MARKER = "partitia-ui: design tokens (begin)".freeze

        desc "Mount partitia-ui (#{MOUNT_PATH}), set up Phlex and RubyUI, its components, the design tokens and Tailwind sources."

        def mount_engine
          if file_matches?(ROUTES, /mount\s+Partitia::Ui::Engine\b/)
            say_status :skip, "#{ROUTES} already mounts Partitia::Ui::Engine", :yellow
          else
            route %(mount Partitia::Ui::Engine => "#{MOUNT_PATH}")
          end
        end

        def phlex_setup
          keep_or_copy "phlex.rb", "config/initializers/phlex.rb"
          keep_or_copy "components_base.rb", "app/components/base.rb"
          keep_or_copy "views_base.rb", "app/views/base.rb"
        end

        def ruby_ui_setup
          keep_or_copy "ruby_ui.rb", "config/initializers/ruby_ui.rb"
          base = "app/components/ruby_ui/base.rb"
          if exist?(base)
            say_status :identical, base, :blue
          else
            # What ruby_ui:install copies (the rest of that installer is Tailwind and JS
            # setup this one does its own way)
            copy_file File.join(ruby_ui_lib, "ruby_ui/base.rb"), base
          end
        end

        def ruby_ui_components
          missing = RUBY_UI_COMPONENTS.reject { |name| exist?("app/components/ruby_ui/#{name.underscore}") }
          if missing.empty?
            say_status :identical, "app/components/ruby_ui (#{RUBY_UI_COMPONENTS.join(', ')})", :blue
          else
            generate_ruby_ui_components(missing)
          end
        end

        def stimulus_controllers
          unless exist?(STIMULUS_APPLICATION)
            left << "Stimulus: the app has none (#{STIMULUS_APPLICATION}). bin/rails turbo:install stimulus:install,\n" \
                    "  then run this generator again (it adds partitia-ui's controllers). Without it a list's filters wait for Apply."
            return
          end

          added = CONTROLLERS.reject { |file| exist?("#{CONTROLLERS_DIR}/partitia_ui/#{file}") }
          CONTROLLERS.each { |file| keep_or_copy "javascript/#{file}", "#{CONTROLLERS_DIR}/partitia_ui/#{file}" }
          # importmap's eagerLoadControllersFrom finds them; a bundler app lists them (RubyUI's way)
          rails_command "stimulus:manifest:update", abort_on_failure: false if added.any? && !exist?("config/importmap.rb") && exist?("bin/rails")
        end

        def seams_initializer
          keep_or_copy "partitia_ui.rb", "config/initializers/partitia_ui.rb"
        end

        def tailwind
          if exist?(TAILWIND_ENTRY)
            tailwind_sources(TAILWIND_ENTRY)
            tailwind_tokens(TAILWIND_ENTRY)
          elsif exist?(CSSBUNDLING_ENTRY)
            tailwind_tokens(CSSBUNDLING_ENTRY)
            left << "Tailwind through cssbundling-rails: add partitia-ui's sources to #{CSSBUNDLING_ENTRY}:\n" \
                    "  @source \"#{Partitia::Ui::Engine.root.join('app/components/partitia/ui')}\";\n" \
                    "  @source \"#{Partitia::Ui::Engine.root.join('app/views/partitia/ui')}\";"
          else
            left << "Tailwind: the app has none. bundle add tailwindcss-rails && bin/rails tailwindcss:install,\n" \
                    "  then run this generator again (it adds partitia-ui's sources and the design tokens)."
          end
        end

        def tailwind_build
          return unless exist?(TAILWIND_ENTRY) && exist?("bin/rails") && tailwindcss_rails?

          rails_command "tailwindcss:build", abort_on_failure: false
        end

        def check_layout
          layouts = %w[app/views/layouts/application.rb app/views/layouts/application.html.erb]
          return if layouts.any? { |layout| file_matches?(layout, /Partitia::Ui::Shell/) }

          left << "The layout: render the shell in yours (README, \"The shell\"):\n" \
                  "  <body><%= render Partitia::Ui::Shell.new(brand: \"My app\") do %><%= yield %><% end %></body>"
        end

        def show_post_install_message
          say <<~MSG, :green

            partitia-ui is mounted at #{MOUNT_PATH}.

            Entry points:
              #{MOUNT_PATH}/tenants   the tenant console (with partitia-tenanted; behind
                                 Partitia::Tenanted.platform_console_guard, 403 until set)

            Its screens render in your layout, inside Partitia::Ui::Shell when the layout uses it;
            menu items come from Partitia::Support.navigation, the user menu from the seams in
            config/initializers/partitia_ui.rb. RubyUI components: app/components/ruby_ui
            (bin/rails generate ruby_ui:component <Name> adds more); their Stimulus controllers
            and partitia-ui's: app/javascript/controllers/ruby_ui and partitia_ui.
          MSG
          return if left.empty?

          say "Left to do:", :yellow
          left.each { |item| say "  - #{item}", :yellow }
        end

        private

        def left = @left ||= []

        def exist?(rel) = File.exist?(File.join(destination_root, rel))

        def read(rel) = File.read(File.join(destination_root, rel))

        def file_matches?(rel, pattern) = exist?(rel) && read(rel).match?(pattern)

        # A file the app owns once written: created when absent, never replaced.
        def keep_or_copy(template_name, rel)
          if exist?(rel)
            say_status :identical, "#{rel} (kept: the app's)", :blue
          else
            copy_file template_name, rel
          end
        end

        def ruby_ui_lib = Gem.loaded_specs.fetch("ruby_ui").full_require_paths.first

        # RubyUI's way: its generator copies each component's source into the app
        # (app/components/ruby_ui/<name>/). It writes under Rails.root, so it runs only
        # when that is where this generator writes (always, from bin/rails generate).
        def generate_ruby_ui_components(names)
          unless File.expand_path(destination_root) == Rails.root.to_s
            raise Thor::Error, "partitia:ui:install: ruby_ui:component writes into Rails.root, not #{destination_root}"
          end

          require "generators/ruby_ui/component_generator"
          Rails::Generators.invoke("ruby_ui:component", names, behavior: :invoke)
        end

        def tailwind_sources(entry)
          return say_status(:identical, "#{entry} (partitia-ui's sources)", :blue) if read(entry).include?(SOURCES_IMPORT)

          line = "\n/* partitia-ui's classes (tailwindcss-rails writes this file from its engine.css) */\n#{SOURCES_IMPORT}\n"
          if read(entry).match?(/^@import\s+["']tailwindcss["'];?\s*$/)
            insert_into_file entry, line, after: /^@import\s+["']tailwindcss["'];?\s*$/
          else
            prepend_to_file entry, "#{line.lstrip}\n"
          end
        end

        def tailwind_tokens(entry)
          css = read(entry)
          if css.include?(TOKENS_MARKER)
            say_status :identical, "#{entry} (design tokens)", :blue
          elsif css.match?(/--primary\s*:/)
            say_status :keep, "#{entry} defines its own design tokens (--primary); not adding partitia-ui's", :yellow
          else
            append_to_file entry, "\n#{File.read(File.join(self.class.source_root, 'tokens.css'))}"
          end
        end

        def tailwindcss_rails?
          exist?("Gemfile.lock") && read("Gemfile.lock").match?(/^\s{4}tailwindcss-rails\s/)
        end
      end
    end
  end
end
