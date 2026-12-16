require "rails/generators/base"
require "partitia/support/generators/helpers"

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
      #   - checks config/database.yml reads Partitia::Support.migrations_paths_yaml, which
      #     iam's migrations reach the app through (ARCHITECTURE §5, Q3).
      #     iam never copies migrations, and leaves database.yml to
      #     partitia:support:install, which owns it.
      #
      # Idempotent: a second run changes nothing and asks nothing.
      #
      # iam works with NO initializer in dev/test — the HMAC key falls back to a
      # non-secret development key and the single-tenant account handle is minted
      # and memoised per process (ADR 0002 §2), which iam warns about.
      class InstallGenerator < Rails::Generators::Base
        include Partitia::Support::Generators::Helpers

        source_root File.expand_path("templates", __dir__)

        INITIALIZER = "config/initializers/partitia_iam.rb".freeze

        desc "Install the app-owned partitia-iam initializer and check database.yml " \
             "reads iam's migrations from the partitia-support registry."

        def create_initializer
          if exist?(INITIALIZER)
            say_status :skip, "#{INITIALIZER} exists", :blue
          else
            @account_handle = Partitia::Iam::Handle.generate unless tenanted?
            template "partitia_iam.rb.tt", INITIALIZER
          end
        end

        def check_migrations_paths = check_migrations_registry

        def print_post_install
          say ""
          say "partitia-iam installed.", :green
          unless tenanted? || account_handle_pinned?
            left << "Pin the account handle (#{INITIALIZER}: c.account_handle = \"<handle>\", or " \
                    "PARTITIA_IAM_ACCOUNT_HANDLE): unpinned, every process mints its own, URNs change, " \
                    "and production refuses to boot."
          end
          print_left
          say "Then:", :green
          say "  - bin/rails db:migrate"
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

        # Under partitia-tenanted the active tenant's handle is the account handle: no pin
        def tenanted?
          !defined?(Partitia::Tenanted).nil?
        end

        def account_handle_pinned? = file_matches?(INITIALIZER, /^\s*[^#\s].*account_handle\s*(\|\|)?=/)
      end
    end
  end
end
