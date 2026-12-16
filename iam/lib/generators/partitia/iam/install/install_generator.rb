require "rails/generators/base"

module Partitia
  module Iam
    module Generators
      # Wires a host Rails app for the iam identity authority:
      #
      #   bin/rails generate partitia:iam:install
      #
      #   - config/initializers/partitia_iam.rb   (app-owned, documents the HMAC key
      #     and the host-tunable knobs; written once, never overwritten). In a
      #     single-tenant app it pins the account handle, minted here once, so URNs
      #     and access-key IDs are the same on every boot (ADR 0002 §2)
      #   - checks config/database.yml reads Partitia::Support.migrations_paths, the
      #     registry iam's migrations reach the app through (ARCHITECTURE §5, Q3).
      #     iam never copies migrations, and leaves database.yml to
      #     partitia:support:install, which owns it.
      #
      # Idempotent: a second run changes nothing and asks nothing.
      #
      # iam works with NO initializer in dev/test — the HMAC key falls back to a
      # non-secret development key and the single-tenant account handle is minted
      # and memoised per process (ADR 0002 §2), which iam warns about.
      class InstallGenerator < Rails::Generators::Base
        source_root File.expand_path("templates", __dir__)

        INITIALIZER = "config/initializers/partitia_iam.rb".freeze
        DATABASE_YML = "config/database.yml".freeze
        REGISTRY = "Partitia::Support.migrations_paths".freeze

        desc "Install the app-owned partitia-iam initializer and check database.yml " \
             "reads iam's migrations from the partitia-support registry."

        def create_initializer
          if File.exist?(File.join(destination_root, INITIALIZER))
            say_status :skip, "#{INITIALIZER} exists", :blue
          else
            @account_handle = Partitia::Iam::Handle.generate unless tenanted?
            template "partitia_iam.rb.tt", INITIALIZER
          end
        end

        def check_migrations_paths
          @registry_wired = File.exist?(database_yml) && File.read(database_yml).include?(REGISTRY)
          if @registry_wired
            say_status :ok, "#{DATABASE_YML} reads #{REGISTRY}", :blue
          else
            say_status :missing, "#{DATABASE_YML} does not read #{REGISTRY}", :yellow
          end
        end

        def print_post_install
          say ""
          say "partitia-iam installed. Still to do:", :green
          unless @registry_wired
            say "  - bin/rails generate partitia:support:install  (points database.yml at the"
            say "    engines' migrations), then bin/rails db:migrate"
          end
          unless tenanted? || account_handle_pinned?
            say "  - Pin the account handle (#{INITIALIZER}: c.account_handle = \"<handle>\", or"
            say "    PARTITIA_IAM_ACCOUNT_HANDLE): unpinned, every process mints its own, URNs change,"
            say "    and production refuses to boot."
          end
          say "  - The HMAC key for access-key secrets derives from secret_key_base. To keep keys"
          say "    valid across a secret_key_base rotation, set PARTITIA_IAM_HMAC_KEY or"
          say "    credentials.partitia_iam.hmac_key."
          say "  - First sign-in: cnfs bootstrap [--tenant <subdomain>] prints LOGIN_URL; open it once"
          say "    (single use, a secret). Plain Rails: bin/rails partitia:iam:bootstrap"
          say "    [TENANT=<subdomain>] URL=<app URL>."
          say "  - In each protected controller:"
          say "      include Partitia::Iam::Authenticatable"
          say "      before_action :require_authentication"
          say "  - Set the app's URN partition: PARTITIA_URN_PARTITION or"
          say "    config/partitia_urn.yml (ADR 0007; default \"#{Partitia::Support::UrnConfig::DEFAULT_PARTITION}\")."
          say ""
        end

        private

        def database_yml = File.join(destination_root, DATABASE_YML)

        # Under partitia-tenanted the active tenant's handle is the account handle: no pin
        def tenanted?
          !defined?(Partitia::Tenanted).nil?
        end

        def account_handle_pinned?
          path = File.join(destination_root, INITIALIZER)
          File.exist?(path) && File.read(path).match?(/^\s*[^#\s].*account_handle\s*(\|\|)?=/)
        end
      end
    end
  end
end
