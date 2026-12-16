module Partitia
  module Support
    module Generators
      # What every family installer does the same way (an engine's install generator, a
      # Rails::Generators::Base):
      #
      #   require "partitia/support/generators/helpers"
      #
      #   class InstallGenerator < Rails::Generators::Base
      #     include Partitia::Support::Generators::Helpers
      #
      #     def check_migrations_paths = check_migrations_registry
      #     def print_post_install
      #       say "appwork-crm is mounted at /crm.", :green
      #       print_left
      #     end
      #   end
      #
      # The files it reads are the host's, under destination_root. Private: Thor makes a
      # step of each public method a generator defines, never of an included module's.
      module Helpers
        DATABASE_YML = "config/database.yml".freeze
        # database.yml reads the engines' migrations (partitia-support)
        REGISTRY = "Partitia::Support.migrations_paths_yaml(".freeze
        # The form before migrations_paths_yaml (nil on an unknown scope)
        OLD_REGISTRY = "Partitia::Support.migrations_paths[".freeze

        private

        def exist?(rel) = File.exist?(File.join(destination_root, rel))

        def read(rel) = File.read(File.join(destination_root, rel))

        def file_matches?(rel, pattern) = exist?(rel) && read(rel).match?(pattern)

        # The host's Gemfile.lock has the gem
        def locked?(gem_name) = file_matches?("Gemfile.lock", /^\s{4}#{Regexp.escape(gem_name)}\s/)

        # What is left for the person to do, printed by print_left
        def left = @left ||= []

        def print_left(title = "Left to do:")
          return if left.empty?

          say title, :yellow
          left.each { |item| say "  - #{item}", :yellow }
        end

        # Whether an initializer sets Partitia::Support.<seam> (current_actor, sign_in_path)
        def actor_seam_wired?(seam)
          Dir.glob(File.join(destination_root, "config/initializers/*.rb"))
             .any? { |path| File.read(path).match?(/^\s*Partitia::Support\.#{seam}\s*=/) }
        end

        # Who an engine acts for and where a signed-out visitor signs in are the app's, set once
        # for every engine (Partitia::Support.current_actor, .sign_in_path): leave what is unset.
        # With partitia-iam the default (the controller's current_user) is right.
        def check_actor_seams
          unless actor_seam_wired?(:current_actor) || locked?("partitia-iam")
            left << "Who acts: unless the controller's current_user is the user, set Partitia::Support.current_actor " \
                    "(config/initializers/partitia_support.rb), once for every engine"
          end
          return if actor_seam_wired?(:sign_in_path) || !locked?("partitia-cognito")

          left << "Sign-in link: in config/initializers/partitia_support.rb, set Partitia::Support.sign_in_path = " \
                  "->(controller) { controller.partitia_cognito.login_path }"
        end

        # Whether database.yml reads the engines' migrations through partitia-support
        # (migrations_paths_yaml); the old migrations_paths[:scope] form does not count.
        def migrations_registry? = file_matches?(DATABASE_YML, /#{Regexp.escape(REGISTRY)}/)

        # The engine's migrations reach the app through partitia-support, never by copying
        # (partitia ARCHITECTURE §5): say whether database.yml reads them, and leave the step
        # that wires it. Returns whether it does.
        def check_migrations_registry
          if migrations_registry?
            say_status :ok, "#{DATABASE_YML} reads #{REGISTRY.delete_suffix('(')}", :blue
            return true
          end

          if file_matches?(DATABASE_YML, /#{Regexp.escape(OLD_REGISTRY)}/)
            say_status :old, "#{DATABASE_YML} reads #{OLD_REGISTRY}:scope] (nil on an unknown scope)", :yellow
          else
            say_status :missing, "#{DATABASE_YML} does not read #{REGISTRY.delete_suffix('(')}", :yellow
          end
          left << "bin/rails generate partitia:support:install  (points database.yml at the engines' migrations)"
          false
        end
      end
    end
  end
end
