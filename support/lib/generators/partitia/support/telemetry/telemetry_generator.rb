require "bundler"
require "rails/generators/base"

module Partitia
  module Support
    module Generators
      # Wires a host app to export spans and report errors (support D7: partitia-support's
      # telemetry over the OTel API; the SDK, exporter and error tracker are the app's):
      #
      #   rails g partitia:support:telemetry
      #
      #   - Gemfile: opentelemetry-sdk, opentelemetry-exporter-otlp, sentry-rails, and
      #     OTel's Rack, ActionPack and ActionView instrumentation (request spans)
      #   - config/initializers/opentelemetry.rb  (SDK config from Partitia::Support::Telemetry::Config,
      #     request tracing behind its rack_tracing setting)
      #   - config/initializers/sentry.rb         (Sentry/GlitchTip, on only when error_dsn is set)
      #
      # Idempotent (ARCHITECTURE §5): gems already in the Gemfile are not re-added,
      # and an existing initializer is the app's and is left alone, so a second run
      # changes nothing and asks nothing. No endpoint or DSN is written into the
      # app; both come from Partitia::Support::Telemetry::Config at boot.
      #
      # Upgrades: an opentelemetry.rb written before request tracing existed gets
      # the request_tracing block injected into its `OpenTelemetry::SDK.configure`
      # block (once: a file that mentions rack_tracing is left alone), and the
      # instrumentation gems are added like any missing gem.
      class TelemetryGenerator < Rails::Generators::Base
        source_root File.expand_path("templates", __dir__)

        desc "Add the OpenTelemetry SDK and sentry-rails, and the initializers that configure them " \
             "from Partitia::Support::Telemetry::Config."

        GEMS = %w[
          opentelemetry-sdk opentelemetry-exporter-otlp sentry-rails
          opentelemetry-instrumentation-rack opentelemetry-instrumentation-action_pack
          opentelemetry-instrumentation-action_view opentelemetry-instrumentation-active_job
          opentelemetry-instrumentation-net_http opentelemetry-instrumentation-active_record
        ].freeze

        OTEL_INITIALIZER = "config/initializers/opentelemetry.rb".freeze

        RETIRED_GEM = /^\s*gem\s+["']partitia-telemetry["'].*\n/

        # Where the request tracing block goes in an existing opentelemetry.rb.
        SDK_CONFIGURE = /^OpenTelemetry::SDK\.configure do \|(\w+)\|\n/

        SENTRY_INITIALIZER = "config/initializers/sentry.rb".freeze

        # Where the trace id block goes in an existing sentry.rb
        SENTRY_INIT = /^\s*Sentry\.init do \|(\w+)\|\n/

        INITIALIZERS = {
          "opentelemetry.rb.tt" => "config/initializers/opentelemetry.rb",
          "sentry.rb.tt" => "config/initializers/sentry.rb"
        }.freeze

        # An app made with the retired partitia-telemetry gem (support D7): its initializers name
        # Partitia::Telemetry, now Partitia::Support::Telemetry, and its Gemfile the gem.
        def upgrade_from_partitia_telemetry
          INITIALIZERS.each_value do |target|
            path = File.join(destination_root, target)
            next unless File.exist?(path) && File.read(path).match?(/Partitia::Telemetry\b/)

            gsub_file target, /Partitia::Telemetry\b/, "Partitia::Support::Telemetry"
            added << "#{target}: Partitia::Telemetry -> Partitia::Support::Telemetry"
          end

          gemfile = File.join(destination_root, "Gemfile")
          return unless File.exist?(gemfile) && File.read(gemfile).match?(RETIRED_GEM)

          gsub_file "Gemfile", RETIRED_GEM, ""
          @gemfile_changed = true
          added << "Gemfile: partitia-telemetry removed (part of partitia-support now)"
        end

        # `bundle add` installs and locks in one step so the app boots after
        # install, but it fails on a gem already in the Gemfile, so add only the
        # missing ones. Runs before the initializers so a failed resolve never
        # leaves an initializer whose `require` can't load.
        def add_gems
          missing = GEMS.reject { |name| gem_in_gemfile?(name) }
          if missing.empty?
            say_status :identical, "Gemfile (#{GEMS.join(", ")})", :blue
            bundle_install if @gemfile_changed
            return
          end

          bundle_add(missing)
          added << "Gemfile: #{missing.join(", ")}"
        end

        def create_initializers
          INITIALIZERS.each do |source, target|
            if File.exist?(File.join(destination_root, target))
              say_status :skip, "#{target} exists (app-owned)", :blue
            else
              template source, target
              added << target
            end
          end
        end

        # An initializer from before a block existed (request tracing, jobs/HTTP/db tracing, the
        # trace id on errors): inject it into the app's configure block, once (a file that
        # mentions its marker is left alone), or say what to add.
        UPGRADES = [
          { file: OTEL_INITIALIZER, marker: "rack_tracing", snippet: "request_tracing.rb", anchor: SDK_CONFIGURE,
            block: "OpenTelemetry::SDK.configure", label: "request tracing (rack_tracing)" },
          { file: OTEL_INITIALIZER, marker: "jobs_tracing", snippet: "instrumentation.rb", anchor: SDK_CONFIGURE,
            block: "OpenTelemetry::SDK.configure", label: "jobs, HTTP and db tracing (jobs_tracing, http_tracing, db_tracing)" },
          { file: SENTRY_INITIALIZER, marker: "otel_trace_id", snippet: "sentry_trace_id.rb", anchor: SENTRY_INIT,
            block: "Sentry.init", label: "the trace id on errors (otel_trace_id)" }
        ].freeze

        def upgrade_initializers
          UPGRADES.each do |upgrade|
            file = upgrade[:file]
            path = File.join(destination_root, file)
            next if added.include?(file) || !File.exist?(path)

            content = File.read(path)
            if content.include?(upgrade[:marker])
              say_status :identical, "#{file} (#{upgrade[:marker]})", :blue
            elsif (match = content.match(upgrade[:anchor]))
              insert_into_file file, snippet(upgrade[:snippet], match[1]) + "\n", after: upgrade[:anchor]
              added << "#{file}: #{upgrade[:label]}"
            else
              say_status :manual, "#{file}: no `#{upgrade[:block]} do |c|` block", :yellow
              say "Add inside it:"
              say snippet(upgrade[:snippet])
            end
          end
        end

        def print_post_install
          say ""
          say "partitia-support telemetry installed.", :green
          if added.empty?
            say "  Nothing added: already installed."
          else
            say "  Added:"
            added.each { |line| say "    #{line}" }
          end
          say ""
          say "Settings: Partitia::Support::Telemetry::Config (config/partitia_telemetry.yml, " \
              "credentials.partitia_telemetry, PARTITIA_TELEMETRY_*). OTEL_* still wins for the SDK."
          say ""
          say "Still to do:"
          say "  pcm up telemetry glitchtip   (the collector and GlitchTip)", :yellow
          say "  then set PARTITIA_TELEMETRY_ERROR_DSN (or credentials partitia_telemetry.error_dsn)."
          say "  Until then error reporting is off."
          say ""
          say "Request spans (Rack, ActionPack, ActionView) are on; PARTITIA_TELEMETRY_RACK_TRACING=false"
          say "(or rack_tracing: false in config/partitia_telemetry.yml) turns them off. Jobs and outgoing"
          say "HTTP are traced too (jobs_tracing, http_tracing); ActiveRecord with db_tracing: true."
          say ""
          say "Production refuses to boot exporting to the localhost default (set PARTITIA_TELEMETRY_OTLP_ENDPOINT"
          say "or OTEL_EXPORTER_OTLP_ENDPOINT) or without PARTITIA_TELEMETRY_ERROR_DSN (sentry-rails is in the app)."
          say ""
          say "Traces export to #{Partitia::Support::Telemetry::Config::DEFAULT_OTLP_ENDPOINT} (OTLP/HTTP) by default;"
          say "view them in Grafana (`pcm show telemetry` for its URL) under Explore -> Tempo."
          say ""
        end

        private

        def added
          @added ||= []
        end

        # The `if Partitia::Support::Telemetry::Config.rack_tracing ... end` block, for the
        # template and for upgrading an existing initializer
        def request_tracing_snippet(var = "c") = snippet("request_tracing.rb", var)

        # A block from templates/, for the templates and for upgrading an existing initializer.
        # `var` is the name the app's configure block gives its configurator (the snippets say
        # `c`, Sentry's `config`).
        def snippet(name, var = nil)
          text = File.read(File.join(self.class.source_root, name))
          return text unless var

          default = name.start_with?("sentry") ? "config" : "c"
          text.gsub(/\b#{default}\.(?=\w)/, "#{var}.")
        end

        def bundle_add(names) = bundle("add #{names.join(" ")}")

        def bundle_install = bundle("install")

        # In the environment before this process's own bundle: with its RUBYOPT (bundler/setup) a gem
        # built from source loads the bundle in its extconf.rb and stops on itself, not installed yet
        # (google-protobuf on a Ruby it has no built gem for). Not with_unbundled_env, which drops
        # the person's BUNDLE_* settings too.
        def bundle(command)
          Bundler.with_original_env { run "bundle #{command}" }
        end

        def gem_in_gemfile?(name)
          gemfile = File.join(destination_root, "Gemfile")
          File.exist?(gemfile) && File.read(gemfile).match?(/^\s*gem\s+["']#{Regexp.escape(name)}["']/)
        end
      end
    end
  end
end
