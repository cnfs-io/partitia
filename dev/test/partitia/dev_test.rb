require "test_helper"

class Partitia::DevTest < ActiveSupport::TestCase
  test ".console raises without a block" do
    error = assert_raises(ArgumentError) { Partitia::Dev.console }
    assert_match(/requires a block/, error.message)
  end

  test ".console yields a Builder and returns nil" do
    yielded = nil
    result = Partitia::Dev.console { |c| yielded = c }

    assert_kind_of Partitia::Dev::Builder, yielded
    assert_nil result
  end

  test ".console appends across calls in registration order (one call per gem)" do
    Partitia::Dev.console { |c| c.reset_task("first:task").namespace(DevFixtures::Chorus, "c") }
    Partitia::Dev.console { |c| c.reset_task("second:task").namespace(DevFixtures::Curry, "c") }

    assert_equal %w[first:task second:task], Partitia::Dev.reset_tasks
    assert_equal [ DevFixtures::Chorus, DevFixtures::Curry ], Partitia::Dev.namespaces.map { |n| n[:module] }
  end

  %i[namespaces models commands prompt_segments before_resets reset_tasks].each do |registry|
    test "registry #{registry} starts empty and is memoized" do
      assert_equal [], Partitia::Dev.public_send(registry)
      assert_same Partitia::Dev.public_send(registry), Partitia::Dev.public_send(registry)
    end
  end

  test "registries are populated without Rails or a console session" do
    assert_nil defined?(Rails::Railtie)
    assert_difference -> { Partitia::Dev.commands.size }, 1 do
      Partitia::Dev.console { |c| c.command(:x) { 1 } }
    end
  end
end
