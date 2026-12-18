require "test_helper"
require "open3"
require "tmpdir"
require "fileutils"
require "rbconfig"

# Runs `partitia:support:install` in a child process: loading Rails' generators
# here would define `Rails` and break the suite's Rails-free charter.
class Partitia::Support::InstallGeneratorTest < ActiveSupport::TestCase
  LINE = "migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:primary) %>".freeze
  FIXTURES = File.expand_path("../fixtures/database_yml", __dir__)

  setup do
    @root = Dir.mktmpdir("partitia-support-install")
    @db_yml = File.join(@root, "config/database.yml")
  end

  teardown { FileUtils.rm_rf(@root) }

  def install_fixture(name, at: @db_yml)
    FileUtils.mkdir_p(File.dirname(at))
    FileUtils.cp(File.join(FIXTURES, name), at)
  end

  private def run_generator
    lib = File.expand_path("../../lib", __dir__)
    script = <<~RUBY
      require "rails/generators"
      require "generators/partitia/support/install/install_generator"
      Partitia::Support::Generators::InstallGenerator.start([], destination_root: ARGV.fetch(0))
    RUBY
    out, status = Open3.capture2e(RbConfig.ruby, "-I", lib, "-e", script, @root, stdin_data: "")

    assert_predicate status, :success?, out
    out
  end

  test "fresh sqlite database.yml: wires development, test and production primary, leaving everything else as it was" do
    install_fixture("sqlite.yml")
    original = File.read(@db_yml)
    out = run_generator
    wired = File.read(@db_yml)

    assert_equal 3, wired.scan(LINE).size
    [ "  database: storage/development.sqlite3\n  #{LINE}\n",
      "  database: storage/test.sqlite3\n  #{LINE}\n",
      "    database: storage/production.sqlite3\n    #{LINE}\n" ].each { |wiring| assert_includes wired, wiring }
    assert_equal original.lines, wired.lines - [ "  #{LINE}\n", "    #{LINE}\n" ]
    assert_includes out, "nothing left to do"
  end

  test "fresh sqlite database.yml: changes nothing and asks nothing on a second run" do
    install_fixture("sqlite.yml")
    run_generator
    once = File.read(@db_yml)
    out = run_generator

    assert_equal once, File.read(@db_yml)
    assert_equal 3, out.scan("identical").size
    refute_match(/insert|Overwrite/, out)
  end

  test "moves the old migrations_paths[:scope] form to migrations_paths_yaml(:scope)" do
    install_fixture("sqlite.yml")
    run_generator
    File.write(@db_yml, File.read(@db_yml).gsub("migrations_paths_yaml(:primary)", "migrations_paths[:primary]"))

    out = run_generator

    assert_equal 3, File.read(@db_yml).scan(LINE).size
    refute_includes File.read(@db_yml), "migrations_paths["
    assert_includes out, "gsub"
  end

  test "wires only the environments still missing" do
    install_fixture("postgresql.yml")
    File.write(@db_yml, File.read(@db_yml).sub("  database: app_test\n", "\\0  #{LINE}\n"))

    out = run_generator

    assert_equal 3, File.read(@db_yml).scan(LINE).size
    assert_includes out, "identical  migrations_paths (test)"
  end

  test "says what to add, and where, when it cannot place the line" do
    FileUtils.mkdir_p(File.dirname(@db_yml))
    File.write(@db_yml, "development:\n  database: d\nproduction:\n  main:\n    database: p\n")

    out = run_generator

    assert_equal "development:\n  database: d\n  #{LINE}\nproduction:\n  main:\n    database: p\n", File.read(@db_yml)
    [ "the host still has to:", "(test): no `test:` block found", "(production):", "Add `#{LINE}`" ].each do |text|
      assert_includes out, text
    end
  end

  test "falls back to test/dummy inside an engine" do
    install_fixture("sqlite.yml", at: File.join(@root, "test/dummy/config/database.yml"))

    run_generator

    assert_equal 3, File.read(File.join(@root, "test/dummy/config/database.yml")).scan(LINE).size
  end

  test "does not look in spec/dummy (no RSpec, support D10)" do
    install_fixture("sqlite.yml", at: File.join(@root, "spec/dummy/config/database.yml"))

    out = run_generator

    assert_includes out, "config/database.yml not found"
    assert_equal 0, File.read(File.join(@root, "spec/dummy/config/database.yml")).scan(LINE).size
  end

  test "says so when there is no database.yml" do
    out = run_generator

    assert_includes out, "config/database.yml not found"
    assert_includes out, "Create config/database.yml"
  end
end
