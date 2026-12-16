require "test_helper"
require "tmpdir"
require "fileutils"
require "pathname"

class Partitia::Support::MigrationsPathsTest < ActiveSupport::TestCase
  Plugin = Struct.new(:root)

  # migrations_paths is process-global — reset it so accumulation never leaks
  # between tests.
  setup do
    @root = Pathname.new(Dir.mktmpdir)
    Partitia::Support.migrations_paths.clear
    FileUtils.mkdir_p(@root.join("db/migrate"))
  end

  teardown { FileUtils.rm_rf(@root) }

  test "collects an existing db/migrate under the :primary key" do
    Partitia::Support.set_migrations_paths_from(Plugin.new(@root))

    assert_equal [ @root.join("db/migrate").to_s ], Partitia::Support.migrations_paths[:primary]
  end

  test "is idempotent — the same plugin twice yields the path once" do
    plugin = Plugin.new(@root)

    Partitia::Support.set_migrations_paths_from(plugin)
    Partitia::Support.set_migrations_paths_from(plugin)

    assert_equal [ @root.join("db/migrate").to_s ], Partitia::Support.migrations_paths[:primary]
  end

  test "skips a plugin whose db/migrate does not exist" do
    FileUtils.rm_rf(@root.join("db"))

    Partitia::Support.set_migrations_paths_from(Plugin.new(@root))

    assert_equal [], Partitia::Support.migrations_paths[:primary]
  end
end
