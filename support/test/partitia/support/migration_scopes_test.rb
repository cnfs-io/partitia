require "test_helper"
require "tmpdir"
require "fileutils"
require "pathname"

class Partitia::Support::MigrationScopesTest < ActiveSupport::TestCase
  setup do
    Partitia::Support.reset_migration_scopes!
    @root = Pathname.new(Dir.mktmpdir)
    FileUtils.mkdir_p(@root.join("db/migrate"))
    FileUtils.mkdir_p(@root.join("db/global_migrate"))
    root = @root
    rails = Module.new
    rails.define_singleton_method(:root) { root }
    stub_const("Rails", rails)
    stub_const("Rails::Engine", Class.new)
  end

  teardown do
    Partitia::Support.reset_migration_scopes!
    FileUtils.rm_rf(@root)
  end

  test "defaults to one :primary scope from db/migrate" do
    assert_equal({ primary: "db/migrate" }, Partitia::Support.migrations_paths_for)
  end

  test "replaces the default with the first registration, and adds to it after" do
    Partitia::Support.register_migration_scopes(tenant: "db/migrate", global: "db/global_migrate")
    Partitia::Support.register_migration_scopes(analytics: "db/analytics_migrate")

    assert_equal({ tenant: "db/migrate", global: "db/global_migrate", analytics: "db/analytics_migrate" },
                 Partitia::Support.migrations_paths_for)
  end

  test "accepts the same scope and folder again, and refuses another folder" do
    Partitia::Support.register_migration_scopes(tenant: "db/migrate")

    Partitia::Support.register_migration_scopes(tenant: "db/migrate")
    error = assert_raises(ArgumentError) { Partitia::Support.register_migration_scopes(tenant: "db/tenant_migrate") }
    assert_match(/already "db\/migrate"/, error.message)
  end

  test "is not mutable from outside (registration is the API)" do
    assert_raises(FrozenError) { Partitia::Support.migrations_paths_for[:x] = "db/x" }
  end

  test "collects the registered scopes when registered before the paths are collected" do
    Partitia::Support.register_migration_scopes(tenant: "db/migrate", global: "db/global_migrate")
    without_plugins { Partitia::Support.collect_migrations_paths! }

    assert_equal({ tenant: [ @root.join("db/migrate").to_s ], global: [ @root.join("db/global_migrate").to_s ] },
                 Partitia::Support.migrations_paths)
  end

  test "collects again when registered after the paths were collected (load order does not matter)" do
    without_plugins do
      Partitia::Support.collect_migrations_paths!

      assert_equal [ :primary ], Partitia::Support.migrations_paths.keys

      Partitia::Support.register_migration_scopes(tenant: "db/migrate", global: "db/global_migrate")
    end

    assert_equal %i[tenant global], Partitia::Support.migrations_paths.keys
    assert_equal [ @root.join("db/global_migrate").to_s ], Partitia::Support.migrations_paths[:global]
  end

  private

  def without_plugins(&) = Partitia::Support.stub(:plugins, [], &)
end
