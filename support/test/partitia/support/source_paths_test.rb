require "test_helper"
require "tmpdir"
require "fileutils"
require "pathname"

class Partitia::Support::SourcePathsTest < ActiveSupport::TestCase
  Plugin = Struct.new(:root)

  # source_paths is process-global — reset it so accumulation never leaks
  # between tests.
  setup do
    @root = Pathname.new(Dir.mktmpdir)
    Partitia::Support.source_paths.clear
  end

  teardown { FileUtils.rm_rf(@root) }

  test "collects app/views and app/helpers that exist, skipping app/components that does not" do
    FileUtils.mkdir_p(@root.join("app/views"))
    FileUtils.mkdir_p(@root.join("app/helpers"))

    Partitia::Support.set_source_paths_from(Plugin.new(@root))

    assert_equal [ @root.join("app/helpers").to_s, @root.join("app/views").to_s ], Partitia::Support.source_paths.sort
  end

  test "records absolute paths" do
    FileUtils.mkdir_p(@root.join("app/views"))

    Partitia::Support.set_source_paths_from(Plugin.new(@root))

    refute_empty Partitia::Support.source_paths
    Partitia::Support.source_paths.each { |path| assert_predicate Pathname.new(path), :absolute? }
  end

  test "is idempotent — the same plugin twice yields each path once" do
    FileUtils.mkdir_p(@root.join("app/views"))
    plugin = Plugin.new(@root)

    Partitia::Support.set_source_paths_from(plugin)
    Partitia::Support.set_source_paths_from(plugin)

    assert_equal 1, Partitia::Support.source_paths.count(@root.join("app/views").to_s)
  end
end
