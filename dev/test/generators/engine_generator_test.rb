require "test_helper"
require "generators/partitia/engine/engine_generator"

class Partitia::Generators::EngineGeneratorTest < ActiveSupport::TestCase
  setup do
    @root = Dir.mktmpdir("partitia-engine-test")
    FileUtils.mkdir_p(File.join(@root, ".github/workflows"))
    File.write(File.join(@root, ".github/workflows/ci.yml"), <<~YAML)
      jobs:
        lint:
          strategy:
            matrix:
              gem: [ chatter, okf ]
        test:
          strategy:
            matrix:
              gem: [ chatter, okf ]
    YAML
    File.write(File.join(@root, ".github/dependabot.yml"), <<~YAML)
      updates:
      - package-ecosystem: bundler
        directories:
          - "/chatter"
          - "/okf"
    YAML
  end

  teardown { FileUtils.remove_entry(@root) }

  test "makes the family's engine: catalog metadata, registered, an installer, a SQLite dummy on the registry" do
    generate("billing", "--layer", "appwork", "--tenancy", "single", "--summary", "Invoices.")

    assert_contains "billing/appwork-billing.gemspec",
      'spec.name        = "appwork-billing"', 'spec.metadata["partitia.tenancy"] = "single"',
      'spec.metadata["partitia.tables"] = "none"', 'spec.add_dependency "partitia-support"', 'spec.summary     = "Invoices."'
    assert_contains "billing/lib/appwork/billing/engine.rb", "isolate_namespace Appwork::Billing", "include Partitia::Support::Engine"
    assert_contains "billing/lib/generators/appwork/billing/install/install_generator.rb", "class InstallGenerator"
    assert_contains "billing/test/dummy/config/database.yml", "adapter: sqlite3", "Partitia::Support.migrations_paths_yaml(:primary)"
    assert_contains "billing/test/dummy/Procfile.dev", "${PORT:-3000}"
    assert_path_exists File.join(@root, "billing/test/dummy/config/application.rb")
    assert_contains "billing/Gemfile", 'gem "partitia-support", path: "#{partitia_gems}/partitia-support"'
    # What an engine of the family does not have
    %w[.github app/views/layouts app/assets/stylesheets].each do |gone|
      assert_not File.exist?(File.join(@root, "billing", gone)), "billing/#{gone} should not exist"
    end
  end

  test "makes a Minitest suite: test_helper with FactoryBot, SimpleCov, a first test, test/dummy" do
    generate("billing", "--layer", "appwork")

    assert_contains "billing/test/test_helper.rb", 'require "rails/test_help"', 'require "minitest/mock"',
      "FactoryBot::Syntax::Methods", 'require_relative "coverage"'
    assert_contains "billing/test/coverage.rb", 'cover "{app,lib}/**/*.rb"'
    assert_contains "billing/test/appwork/billing_test.rb", "class Appwork::BillingTest < ActiveSupport::TestCase",
      "Partitia::Support.engines, Appwork::Billing::Engine"
    assert_path_exists File.join(@root, "billing/lib/appwork/billing/factories/.keep")
    assert_path_exists File.join(@root, "billing/test/factories/.keep")
    %w[spec .rspec test/integration].each do |gone|
      assert_not File.exist?(File.join(@root, "billing", gone)), "billing/#{gone} should not exist"
    end
  end

  test "makes its tooling: rake test, SimpleCov from bin/rails, the test gems, rubocop-minitest" do
    generate("billing", "--layer", "appwork")

    assert_contains "billing/Rakefile", "Rake::TestTask.new(:test)", "task default: :test"
    assert_contains "billing/bin/rails", %(require "bundler/setup" if File.exist?(ENV["BUNDLE_GEMFILE"])\nrequire_relative "../test/coverage"\n)
    assert_contains "billing/Gemfile", 'gem "rubocop-minitest"', 'gem "minitest-mock"', 'gem "simplecov"', 'gem "factory_bot_rails"'
    assert_not_includes read("billing/Gemfile"), "rspec"
    assert_contains "billing/.rubocop.yml", "rubocop-minitest", "NewCops: enable", "test/dummy/db/schema.rb"
    assert_contains "billing/.gitignore", "/coverage/"
  end

  test "inherits the repo's .rubocop-base.yml when it has one" do
    File.write(File.join(@root, ".rubocop-base.yml"), "AllCops:\n  NewCops: enable\n")
    generate("billing", "--layer", "appwork")

    assert_contains "billing/.rubocop.yml", "inherit_from: ../.rubocop-base.yml"
    assert_not_includes read("billing/.rubocop.yml"), "inherit_gem"
  end

  test "adds it to every CI matrix line and to dependabot's directories, in order" do
    generate("crm", "--layer", "appwork")

    assert_equal 2, read(".github/workflows/ci.yml").scan("gem: [ chatter, crm, okf ]").size
    assert_contains ".github/dependabot.yml", %(    - "/chatter"\n    - "/crm"\n    - "/okf"\n)
  end

  test "makes a partitia engine with its siblings by path, and refuses what is not a name, a layer or new" do
    generate("audit", "--layer", "partitia")

    assert_contains "audit/Gemfile", 'gem "partitia-support", path: "../support"'
    assert_contains "audit/lib/partitia/audit/engine.rb", "isolate_namespace Partitia::Audit"
    assert_match(/not an engine name/, refusal("Bad-Name"))
    assert_match(/--layer is partitia or appwork/, refusal("x", "--layer", "other"))
    assert_match(/already there/, refusal("audit", "--layer", "partitia"))
  end

  private
    def generate(*args)
      capture = StringIO.new
      $stdout = capture
      Partitia::Generators::EngineGenerator.start(args, destination_root: @root)
    ensure
      $stdout = STDOUT
    end

    # What the generator says on stderr when it refuses, whether or not it exits.
    def refusal(*args)
      _, err = capture_io do
        generate(*args)
      rescue SystemExit
        nil
      end
      err
    end

    def read(path) = File.read(File.join(@root, path))

    def assert_contains(path, *snippets)
      content = read(path)

      snippets.each { |snippet| assert_includes content, snippet, path }
    end
end
