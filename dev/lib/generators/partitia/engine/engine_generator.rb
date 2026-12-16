require "fileutils"
require "tmpdir"
require "rails/generators"
require "rails/generators/rails/plugin/plugin_generator"

module Partitia
  module Generators
    # An engine of the family, in the repo you are in (cnfs new engine <name> --layer <layer>):
    #
    #   <name>/<layer>-<name>.gemspec    the catalog metadata (ARCHITECTURE §9), partitia-support
    #   lib/<layer>/<name>/engine.rb     include Partitia::Support::Engine (its migrations reach a
    #                                    host in place), isolate_namespace
    #   lib/generators/<layer>/<name>/install   the installer skeleton (§5)
    #   test/dummy                       a host app on SQLite, its database.yml reading the
    #                                    registry, Procfile.dev on $PORT
    #   lib/<layer>/<name>/factories     its FactoryBot factories, shipped in the gem (paths["factories"])
    #   test/test_helper.rb, test/coverage.rb, test/factories, a first test: Minitest (bin/rails
    #                                    test, rake test), FactoryBot, minitest-mock, SimpleCov
    #   Gemfile, Rakefile, .gitignore, .rubocop.yml (the repo's .rubocop-base.yml when it has one, with
    #                                    rubocop-minitest), bin/rubocop, AGENTS.md, README.md
    #
    # and the repo's CI matrix (.github/workflows/ci.yml) and dependabot.yml name it, so cnfs
    # check passes on the first run (but the lockfile's platforms: bundle, then cnfs check).
    # The skeleton is Rails' own `rails plugin new <layer>-<name> --mountable`, then the family's
    # files over it: no layout, stylesheet or per-gem workflow (ADR 0008; the repo has one CI).
    class EngineGenerator < Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      LAYERS = %w[partitia appwork].freeze
      TENANCIES = %w[single multi any].freeze

      argument :engine_name, type: :string, banner: "NAME"
      class_option :layer, type: :string, default: "appwork", desc: "partitia or appwork: the gem's prefix and namespace"
      class_option :tenancy, type: :string, default: "any", desc: "partitia.tenancy: single, multi or any"
      class_option :summary, type: :string, default: nil, desc: "The gemspec's one-line summary"

      desc "Make an engine of the family: rails plugin new, then the family's files over it, and the repo's CI and dependabot entries."

      def check_arguments
        raise Thor::Error, "not an engine name: #{engine_name} (snake_case)" unless engine_name.match?(/\A[a-z][a-z0-9_]*\z/)
        raise Thor::Error, "--layer is partitia or appwork, not #{layer}" unless LAYERS.include?(layer)
        raise Thor::Error, "--tenancy is single, multi or any, not #{options[:tenancy]}" unless TENANCIES.include?(options[:tenancy])
        raise Thor::Error, "#{engine_name} is already there" if File.exist?(File.join(destination_root, engine_name))
      end

      # Rails' generator, in a temporary dir (it changes into the app it makes; we change back)
      def plugin
        pwd = Dir.pwd
        Dir.mktmpdir("partitia-engine") do |tmp|
          Rails::Generators::PluginGenerator.start(
            [ File.join(tmp, gem_name), "--mountable", "--dummy-path=test/dummy", "--skip-git", "--skip-bundle",
              "--skip-system-test", "--skip-javascript", "--skip-asset-pipeline", "--skip-action-mailbox",
              "--skip-action-text", "--skip-active-storage", "--skip-action-cable", "--quiet" ]
          )
          Dir.chdir(pwd)
          FileUtils.mv(File.join(tmp, gem_name), File.join(destination_root, engine_name))
        end
      ensure
        Dir.chdir(pwd)
      end

      # What the family does not have in an engine: a per-gem workflow, a layout, a stylesheet;
      # and Rails' empty integration test (the first test is ours)
      def prune
        [ ".github", "app/views/layouts", "app/assets/stylesheets", "test/integration" ].each do |path|
          remove_dir(File.join(engine_name, path)) if File.exist?(File.join(destination_root, engine_name, path))
        end
      end

      def family_files
        template "gemspec.tt", "#{engine_name}/#{gem_name}.gemspec", force: true # §5: stock file only
        template "Gemfile.tt", "#{engine_name}/Gemfile", force: true # §5: stock file only
        template "Rakefile.tt", "#{engine_name}/Rakefile", force: true # §5: stock file only
        template "rubocop.yml.tt", "#{engine_name}/.rubocop.yml", force: true # §5: stock file only
        template "lib/entry.rb.tt", "#{engine_name}/lib/#{layer}/#{engine_name}.rb", force: true # §5: stock file only
        template "lib/engine.rb.tt", "#{engine_name}/lib/#{layer}/#{engine_name}/engine.rb", force: true # §5: stock file only
        template "lib/install_generator.rb.tt", "#{engine_name}/lib/generators/#{layer}/#{engine_name}/install/install_generator.rb"
        template "test/test_helper.rb.tt", "#{engine_name}/test/test_helper.rb", force: true # §5: stock file only
        template "test/coverage.rb.tt", "#{engine_name}/test/coverage.rb"
        template "test/engine_test.rb.tt", "#{engine_name}/test/#{layer}/#{engine_name}_test.rb", force: true # §5: stock file only
        template "test/dummy/config/database.yml.tt", "#{engine_name}/test/dummy/config/database.yml", force: true # §5: stock file only
        template "test/dummy/Procfile.dev.tt", "#{engine_name}/test/dummy/Procfile.dev", force: true # §5: stock file only
        template "gitignore.tt", "#{engine_name}/.gitignore"
        template "AGENTS.md.tt", "#{engine_name}/AGENTS.md"
        template "README.md.tt", "#{engine_name}/README.md", force: true # §5: stock file only
        create_file "#{engine_name}/test/dummy/app/components/.keep", ""
        create_file "#{engine_name}/lib/#{layer}/#{engine_name}/factories/.keep", "" # published (paths["factories"])
        create_file "#{engine_name}/test/factories/.keep", "" # the dummy host's own
      end

      # COVERAGE=1 starts SimpleCov before bin/rails loads the engine, so lib/ counts
      def coverage
        inject_into_file "#{engine_name}/bin/rails", %(require_relative "../test/coverage"\n),
          after: /^require "bundler\/setup".*\n/
      end

      # The repo's CI matrix (every gem: [ ... ] line) and dependabot's bundler directories
      def repo_wiring
        ci = File.join(destination_root, ".github/workflows/ci.yml")
        if File.exist?(ci)
          gsub_file ci, /^(\s*gem:\s*\[)([^\]]*)\]/ do |line|
            head, list = line.match(/^(\s*gem:\s*\[)([^\]]*)\]/).captures
            gems = (list.split(",").map(&:strip).reject(&:empty?) + [ engine_name ]).uniq.sort
            "#{head} #{gems.join(', ')} ]"
          end
        end
        dependabot = File.join(destination_root, ".github/dependabot.yml")
        return unless File.exist?(dependabot) && !File.read(dependabot).include?(%("/#{engine_name}"))

        dirs = File.read(dependabot).scan(%r{^(\s*)- "/([^"]+)"$})
        return if dirs.empty?

        after = dirs.map(&:last).select { |d| d < engine_name }.last
        line = %(#{dirs.first.first}- "/#{engine_name}"\n)
        if after
          insert_into_file dependabot, line, after: %r{- "/#{Regexp.escape(after)}"\n}
        else
          insert_into_file dependabot, line, before: %r{^\s*- "/#{Regexp.escape(dirs.first.last)}"\n}
        end
      end

      private

      def layer = options[:layer]
      def gem_name = "#{layer}-#{engine_name}"
      def layer_module = layer.camelize
      def engine_module = engine_name.camelize
      def full_module = "#{layer_module}::#{engine_module}"
      def tenancy = options[:tenancy]
      def summary = options[:summary] || "TODO: what #{gem_name} does, in one line."
      def appwork? = layer == "appwork"
      # The repo's shared RuboCop config (partitia's and appwork's root .rubocop-base.yml)
      def rubocop_base? = File.exist?(File.join(destination_root, ".rubocop-base.yml"))
    end
  end
end
