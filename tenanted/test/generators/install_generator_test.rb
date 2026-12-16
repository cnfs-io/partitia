require "test_helper"
require "rails/generators"
require "generators/partitia/tenanted/install/install_generator"
require "tmpdir"

class Partitia::Tenanted::Generators::InstallGeneratorTest < ActiveSupport::TestCase
  RAILTIES_TEMPLATES = Pathname.new(Gem.loaded_specs.fetch("railties").full_gem_path)
    .join("lib/rails/generators/rails/app/templates")

  setup do
    @app = Pathname.new(Dir.mktmpdir("tenanted-install"))

    write "app/models/application_record.rb", <<~RUBY
      class ApplicationRecord < ActiveRecord::Base
        primary_abstract_class
      end
    RUBY
    write "app/controllers/application_controller.rb", <<~RUBY
      class ApplicationController < ActionController::Base
        allow_browser versions: :modern
      end
    RUBY
    write "config/environments/development.rb", <<~RUBY
      require "active_support/core_ext/integer/time"

      Rails.application.configure do
        config.enable_reloading = true
      end
    RUBY
    write "config/application.rb", <<~RUBY
      module Fresh
        class Application < Rails::Application
          config.load_defaults 8.1
        end
      end
    RUBY
  end

  teardown { FileUtils.remove_entry(@app) }

  # config/database.yml exactly as `rails new` (SQLite) renders it, from
  # railties' own template, for the given option variant.
  def stock_database_yml(skip_solid: false, skip_kamal: false, skip_action_cable: false)
    options = Struct.new(:skip_solid?, :skip_kamal?, :skip_action_cable?)
                    .new(skip_solid, skip_kamal, skip_action_cable)
    source = RAILTIES_TEMPLATES.join("config/databases/sqlite3.yml.tt").read
    ERB.new(source, trim_mode: "-").result_with_hash(options: options)
  end

  def write(path, content)
    @app.join(path).dirname.mkpath
    @app.join(path).write(content)
  end

  def new_generator
    Partitia::Tenanted::Generators::InstallGenerator.new([], {}, destination_root: @app.to_s)
  end

  # Any prompt (a Thor file collision) is a failure: the generator must never ask.
  def without_prompts(&)
    Thor::LineEditor.stub(:readline, ->(*) { raise "generator asked a question" }, &)
  end

  # Runs the generator with rails_command recorded, not run. Returns the
  # generator, its output and the rails commands it asked for.
  def run_generator
    generator = new_generator
    commands = []
    generator.define_singleton_method(:rails_command) { |*args, **| commands << args }
    output = without_prompts { capture_io { generator.invoke_all }.first }
    [ generator, output, commands ]
  end

  def snapshot
    Dir.glob("**/*", base: @app.to_s).sort.select { |f| @app.join(f).file? }
       .to_h { |f| [ f, @app.join(f).read ] }
  end

  def database_config
    yaml = @app.join("config/database.yml").read.gsub(/<%=.*?%>/m, "ERB")
    YAML.safe_load(yaml, aliases: true)
  end

  # On a fresh `rails new` app

  test "wires every environment with a global and a tenanted plane from the registry" do
    write "config/database.yml", stock_database_yml
    run_generator

    raw = @app.join("config/database.yml").read

    assert_includes raw, "<%= Partitia::Support.migrations_paths_yaml(:global) %>"
    assert_includes raw, "<%= Partitia::Support.migrations_paths_yaml(:tenant) %>"

    config = database_config
    %w[development test production].each do |env|
      assert_equal({ "database" => "storage/#{env}.sqlite3", "migrations_paths" => "ERB" },
                   config[env]["global"].slice("database", "migrations_paths"))
      assert_equal({ "database" => "storage/#{env}/%{tenant}.sqlite3", "migrations_paths" => "ERB", "tenanted" => true },
                   config[env]["tenant"].slice("database", "migrations_paths", "tenanted"))
    end
  end

  test "keeps the stock Solid databases in production" do
    write "config/database.yml", stock_database_yml
    run_generator

    production = database_config["production"]

    assert_equal %w[global tenant cache queue cable], production.keys
    assert_equal({ "database" => "storage/production_queue.sqlite3", "migrations_paths" => "db/queue_migrate" },
                 production["queue"].slice("database", "migrations_paths"))
  end

  test "wires ApplicationRecord, ApplicationController, subdomains, controllers and the initializer" do
    write "config/database.yml", stock_database_yml
    run_generator

    assert_includes @app.join("app/models/application_record.rb").read, %(tenanted "tenant")
    assert_includes @app.join("app/controllers/application_controller.rb").read,
                    "include Partitia::Tenanted::TenantResolution"
    assert_includes @app.join("config/environments/development.rb").read, "tld_length = 0"
    assert_predicate @app.join("app/controllers/tenant_not_found_controller.rb"), :exist?
    # Headless (ADR 0008): the tenant console is partitia-ui's
    assert_not @app.join("app/controllers/tenants_controller.rb").exist?
    assert_includes @app.join("config/initializers/partitia_tenanted.rb").read, "platform_console_guard"
  end

  test "leaves the migration scopes to the engine (nothing registered in application.rb)" do
    write "config/database.yml", stock_database_yml
    run_generator

    assert_not_includes @app.join("config/application.rb").read, "migrations_paths_for"
  end

  test "migrates the global database" do
    write "config/database.yml", stock_database_yml
    _, _, commands = run_generator

    assert_includes commands, [ "db:migrate" ]
  end

  test "prints the entry points and what the host still has to do" do
    write "config/database.yml", stock_database_yml
    _, output = run_generator

    [ "/tenant-unknown", "partitia-ui", "platform_console_guard", "provision_platform!",
      "partitia:tenanted:migrate:status" ].each { |text| assert_includes output, text }
  end

  test "changes nothing and asks nothing on a second run" do
    write "config/database.yml", stock_database_yml
    run_generator
    before = snapshot

    _, output = run_generator

    assert_equal before, snapshot
    assert_no_match(/^\s+(create|force|conflict|insert|append)\s/, output)
  end

  # With the stock file's variants

  test "recognises --skip-solid (single production database)" do
    write "config/database.yml", stock_database_yml(skip_solid: true)
    run_generator

    assert_equal %w[global tenant], database_config["production"].keys
  end

  test "recognises --skip-kamal --skip-action-cable" do
    write "config/database.yml", stock_database_yml(skip_kamal: true, skip_action_cable: true)
    run_generator

    assert_equal %w[global tenant cache queue], database_config["production"].keys
  end

  test "writes the tenanted layout when there is no database.yml" do
    run_generator

    assert_same true, database_config["test"]["tenant"]["tenanted"]
  end

  test "leaves a database.yml that already has the tenanted layout as it is" do
    custom_tenanted = Rails.root.join("config/database.yml").read + "\n# hand edit kept\n"
    write "config/database.yml", custom_tenanted
    _, output = run_generator

    assert_equal custom_tenanted, @app.join("config/database.yml").read
    assert_match(/skip.*already has the global and tenant planes/, output)
  end

  # When database.yml is customized

  test "stops before changing any file and prints the layout to adopt" do
    write "config/database.yml", stock_database_yml.sub("timeout: 5000", "timeout: 10000")
    before = snapshot

    error = assert_raises(Thor::Error) { capture_io { run_generator } }
    assert_match(/customized; not changed/, error.message)
    assert_equal before, snapshot
  end

  test "names the environments to change and shows the tenanted blocks" do
    write "config/database.yml", stock_database_yml.sub("timeout: 5000", "timeout: 10000")
    generator = new_generator
    output, = capture_io do
      without_prompts { assert_raises(Thor::Error) { generator.configure_database } }
    end

    assert_includes output, "development, test, production"
    assert_includes output, "tenanted: true"
    assert_includes output, "<%= Partitia::Support.migrations_paths_yaml(:global) %>"
  end

  test "treats a file wired for development only as customized" do
    write "config/database.yml", stock_database_yml.sub("timeout: 5000", "timeout: 10000")
    partial = Rails.root.join("config/database.yml").read
                   .sub(/^test:.*\z/m, "test:\n  <<: *default\n  database: storage/test.sqlite3\n")
    write "config/database.yml", partial

    generator = new_generator
    output, = capture_io do
      without_prompts { assert_raises(Thor::Error) { generator.configure_database } }
    end

    assert_includes output, "lack the global and tenant databases:\ntest, production\n"
    assert_equal partial, @app.join("config/database.yml").read
  end
end
