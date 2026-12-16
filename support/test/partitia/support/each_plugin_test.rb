require "test_helper"

class Partitia::Support::EachPluginTest < ActiveSupport::TestCase
  # each_plugin is the sole place the "Rails first, then plugins, Engine-guarded"
  # walk lives. Rails is a module (not an Engine); plugins must be Engine
  # subclasses. Stub both so the walk can be exercised without a booted app.
  setup do
    @rails = Module.new
    @engine_base = Class.new
    @plugin_a = Class.new(@engine_base)
    @plugin_b = Class.new(@engine_base)
    stub_const("Rails", @rails)
    stub_const("Rails::Engine", @engine_base)
  end

  test "yields Rails first, then registered plugins in registration order" do
    yielded = []
    Partitia::Support.stub(:plugins, [ @plugin_a, @plugin_b ]) do
      Partitia::Support.each_plugin { |plugin| yielded << plugin }
    end

    assert_equal [ @rails, @plugin_a, @plugin_b ], yielded
  end

  test "raises on a non-Engine member of plugins" do
    Partitia::Support.stub(:plugins, [ Class.new ]) do
      error = assert_raises(RuntimeError) { Partitia::Support.each_plugin { |_| } }
      assert_match(/must be a Rails Engine/, error.message)
    end
  end

  test "returns an Enumerator when called without a block" do
    Partitia::Support.stub(:plugins, [ @plugin_a ]) do
      assert_kind_of Enumerator, Partitia::Support.each_plugin
      assert_equal [ @rails, @plugin_a ], Partitia::Support.each_plugin.to_a
    end
  end
end
