require "rails/generators/base"
require "partitia/support/generators/helpers"

module Partitia
  module Anfs
    module Generators
      # Wires partitia-anfs into a host app:
      #
      #   bin/rails generate partitia:anfs:install
      #
      #   - config/partitia_anfs.yml  (non-secret: the grant, the timeout; the url and the
      #     token file when the app's anfs is not this machine's socket)
      #
      # Idempotent (ARCHITECTURE §5): a second run changes nothing and asks nothing. The engine
      # has no routes, tables or views: nothing is mounted or migrated.
      class InstallGenerator < Rails::Generators::Base
        include Partitia::Support::Generators::Helpers

        source_root File.expand_path("templates", __dir__)

        desc "Install config/partitia_anfs.yml (where anfs's toolkit API is, the grant) and say what is left."

        def create_config
          path = "config/partitia_anfs.yml"
          return say_status(:skip, "#{path} exists", :yellow) if exist?(path)

          template "partitia_anfs.yml", path
        end

        def print_post_install
          say ""
          say "partitia-anfs installed.", :green
          say "  config: config/partitia_anfs.yml (grant read; url none: this machine's anfs socket)"
          say "  models: anfs-model's (Anfs::Space, Anfs::Model::Wim::Item, ...), through the engine's client"
          say ""
          left << "anfs on this host with anfsd running: anfs rpc's socket (anfs setup)"
          left << "writes: grant: write, and the write token (PARTITIA_ANFS_GRANT=write; url's token_file token.write)"
          left << "another host or a container: url (PARTITIA_ANFS_URL) and the token (credentials or PARTITIA_ANFS_TOKEN)"
          print_left
          say ""
        end

        private

        def app_name
          name = Rails.application&.class&.module_parent_name || File.basename(destination_root)
          name.to_s.underscore.dasherize
        end
      end
    end
  end
end
