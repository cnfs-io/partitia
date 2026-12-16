require "test_helper"

class Partitia::Dev::BuilderTest < ActiveSupport::TestCase
  setup { @builder = Partitia::Dev::Builder.new }

  test "#namespace registers the module with a stringified letter" do
    @builder.namespace(DevFixtures::Chorus, :c)

    assert_equal [ { module: DevFixtures::Chorus, letter: "c" } ], Partitia::Dev.namespaces
  end

  test "#model registers a single class with a stringified letter" do
    @builder.model(DevFixtures::Tenant, :t)

    assert_equal [ { klass: DevFixtures::Tenant, letter: "t" } ], Partitia::Dev.models
  end

  test "#command registers a symbolized name and the block" do
    body = proc { |name = ""| name }
    @builder.command("vst", &body)

    assert_equal [ { name: :vst, body: body } ], Partitia::Dev.commands
  end

  test "#command raises without a block" do
    error = assert_raises(ArgumentError) { @builder.command(:vst) }
    assert_match(/command :vst requires a block/, error.message)
    assert_empty Partitia::Dev.commands
  end

  test "#prompt_segment stores color and block as inert data" do
    body = proc { "acme" }
    @builder.prompt_segment(color: :blue, &body)

    assert_equal [ { color: :blue, body: body } ], Partitia::Dev.prompt_segments
  end

  test "#prompt_segment defaults color to nil" do
    @builder.prompt_segment { "x" }

    assert_nil Partitia::Dev.prompt_segments.first[:color]
  end

  test "#prompt_segment does not touch the Prompt module at registration time" do
    @builder.prompt_segment { "x" }

    assert_empty Partitia::Dev::Console::Prompt.segment_registry
  end

  test "#prompt_segment raises without a block" do
    error = assert_raises(ArgumentError) { @builder.prompt_segment(color: :red) }
    assert_match(/requires a block/, error.message)
  end

  test "#before_reset registers blocks in order" do
    first = proc { 1 }
    second = proc { 2 }
    @builder.before_reset(&first).before_reset(&second)

    assert_equal [ first, second ], Partitia::Dev.before_resets
  end

  test "#before_reset raises without a block" do
    error = assert_raises(ArgumentError) { @builder.before_reset }
    assert_match(/requires a block/, error.message)
  end

  test "#reset_task stringifies the task name" do
    @builder.reset_task(:"okf:sync")

    assert_equal [ "okf:sync" ], Partitia::Dev.reset_tasks
  end

  test "is chainable across every contribution kind" do
    result = @builder
      .namespace(DevFixtures::Chorus, "c")
      .model(DevFixtures::Tenant, "t")
      .command(:hello) { "hi" }
      .prompt_segment(color: :blue) { "seg" }
      .before_reset { nil }
      .reset_task("my_gem:sync")

    assert_same @builder, result
    %i[namespaces models commands prompt_segments before_resets reset_tasks].each do |registry|
      assert_equal 1, Partitia::Dev.public_send(registry).size, registry
    end
  end
end
