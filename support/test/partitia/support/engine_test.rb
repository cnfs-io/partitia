require "test_helper"

# The engine contract without Rails (the suite's charter); booted, engine_app_test.rb.
class Partitia::Support::EngineTest < ActiveSupport::TestCase
  teardown { Partitia::Support.reset! }

  test "only a Rails::Engine may include it" do
    error = assert_raises(ArgumentError) { Class.new { include Partitia::Support::Engine } }

    assert_match(/is not a Rails::Engine/, error.message)
  end

  test "without Rails there are no engines, one family and the default scope" do
    assert_empty Partitia::Support.engines
    assert_equal Set["Partitia"], Partitia::Support.component_namespaces
    assert_equal({ primary: "db/migrate" }, Partitia::Support.migration_scopes)
  end

  test "a scope that is not there raises, never nil" do
    Partitia::Support.stub(:migration_scopes, { primary: "db/migrate" }) do
      Partitia::Support.stub(:each_engine, []) do
        error = assert_raises(Partitia::Support::UnknownMigrationScope) { Partitia::Support.migrations_paths_yaml(:tenant) }

        assert_match(/no migration scope :tenant; the app has :primary/, error.message)
        assert_equal "[]", Partitia::Support.migrations_paths_yaml(:primary)
        assert_raises(KeyError) { Partitia::Support.migrations_paths.fetch(:tenant) }
      end
    end
  end

  test "freeze! closes it and reset! opens it again" do
    Partitia::Support.freeze!

    assert_predicate Partitia::Support, :frozen?
    assert_raises(Partitia::Support::RegistryFrozen) { Partitia::Support.ensure_open!("x") }
    assert_predicate Partitia::Support.component_namespaces, :frozen?

    Partitia::Support.reset!

    refute_predicate Partitia::Support, :frozen?
    Partitia::Support.ensure_open!("x")
  end

  test "reset! also resets logging, extensions and navigation" do
    Partitia::Support::Logging.levels["x"] = :debug
    Partitia::Support.navigation.add(:main, :x, label: "x", path: "/x")

    Partitia::Support.reset!

    assert_nil Partitia::Support::Logging.levels["x"]
    assert_empty Partitia::Support.navigation.items(:main)
  end
end
