require "test_helper"
require "json"
require "open3"
require "rbconfig"

# The engine contract (Partitia::Support::Engine) on a booted Rails app
# (test/fixtures/engine_app), each case in its own process: boot is global to a process, and
# this suite runs without Rails.
class Partitia::Support::EngineAppTest < ActiveSupport::TestCase
  def boot(scenario, env: "development", vars: {})
    out, status = Open3.capture2e({ "SCENARIO" => scenario, "RAILS_ENV" => env, **vars }, RbConfig.ruby,
                                  "-I", File.expand_path("../../../lib", __dir__),
                                  File.expand_path("../../fixtures/engine_app/app.rb", __dir__))
    line = out.lines.reverse.find { |l| l.start_with?("{") }
    raise "#{scenario} printed no result (#{status}):\n#{out}" unless line

    [ JSON.parse(line, symbolize_names: true), out ]
  end

  test "finds the engines that include it, by name, and their families" do
    seen, = boot("single")

    assert_equal %w[Fam::Alpha::Engine Partitia::Beta::Engine], seen[:engines] # not Outside::Engine
    assert_equal %w[Fam Partitia], seen[:families]
    assert_equal "fam_alpha", seen[:tag]
  end

  test "one primary scope: the app's db/migrate first, then each engine's paths" do
    seen, = boot("single")

    expected = %w[db/migrate engines/alpha/db/migrate engines/beta/db/migrate]

    assert_equal({ primary: "db/migrate" }, seen[:scopes])
    assert_equal({ primary: expected }, seen[:paths])
    assert_equal({ primary: expected }, seen[:config]) # database.yml's migrations_paths_yaml
  end

  test "an engine's declared scopes replace the default, each read from its own paths key" do
    seen, = boot("tenanted")

    assert_equal({ tenant: "db/migrate", global: "db/global_migrate" }, seen[:scopes])
    assert_equal %w[engines/tenancy/db/global_migrate], seen[:config][:global]
    assert_includes seen[:config][:tenant], "engines/alpha/db/migrate"
  end

  test "factories, seed schemas and seeds come from each engine's paths" do
    seen, = boot("single")

    # paths["factories"]: lib/<family>/<engine>/factories, declared by the contract
    assert_equal %w[engines/beta/lib/partitia/beta/factories], seen[:factories]
    assert_equal [ [ "Partitia::Beta::Engine", %w[beta/things] ] ], seen[:seed_schemas]
    assert_equal %w[engines/beta/db/seeds.rb], seen[:seeds]
  end

  test "closes after boot: a late include raises" do
    seen, = boot("single")

    assert seen[:frozen]
    assert_equal "Partitia::Support::RegistryFrozen", seen.dig(:late, :error)
  end

  test "an unknown scope raises, in Ruby and from database.yml" do
    seen, = boot("single")

    assert_equal "Partitia::Support::UnknownMigrationScope", seen.dig(:unknown, :error)
    assert_match(/no migration scope :nope; the app has :primary/, seen.dig(:unknown, :message))

    seen, = boot("unknown")

    assert_equal "Partitia::Support::UnknownMigrationScope", seen[:error]
    assert_match(/no migration scope :tenant/, seen[:message])
  end

  test "fails the boot when the primary database sets no migrations_paths" do
    seen, = boot("none")

    assert_equal "Partitia::Support::MigrationsPathsIncomplete", seen[:error]
    assert_match(%r{development\.primary sets no migrations_paths, so it would not run .*engines/alpha/db/migrate}, seen[:message])
  end

  test "fails the boot when a database reads a scope's migrations but not all of them" do
    seen, = boot("partial")

    assert_equal "Partitia::Support::MigrationsPathsIncomplete", seen[:error]
    assert_match(%r{development\.primary reads the :primary migrations but misses .*engines/beta/db/migrate\z}, seen[:message])
    refute_match(/cache/, seen[:message]) # a database of its own folders is not checked
  end

  test "logs it instead while the app is being made (PARTITIA_SUPPORT_INSTALLING: its installers boot it)" do
    seen, out = boot("none", vars: { "PARTITIA_SUPPORT_INSTALLING" => "1" })

    assert seen[:frozen]
    assert_match(/database.yml misses engine migrations/, out)
  end

  test "logs it in production instead" do
    seen, out = boot("none", env: "production")

    assert seen[:frozen]
    assert_match(/ERROR -- : database.yml misses engine migrations/, out)
  end

  test "runs the configs' production checks after boot, in production only" do
    seen, = boot("single", env: "production", vars: { "PROBE_KEY" => "literal" })

    assert_equal "Partitia::Support::Config::ProductionError", seen[:error]
    assert_equal "probe: key is the literal", seen[:message]

    seen, = boot("single", vars: { "PROBE_KEY" => "literal" })

    assert seen[:frozen]
  end
end
