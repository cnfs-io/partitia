require "test_helper"

class Partitia::Dev::ConsoleTest < ActiveSupport::TestCase
  Console = Partitia::Dev::Console

  # Records the namespaces it is asked to load.
  class FakeAutoloader
    attr_reader :loaded

    def initialize = @loaded = []
    def eager_load_namespace(mod) = @loaded << mod
  end

  # Records whether the whole app was eager loaded.
  class FakeApplication
    attr_reader :eager_loaded

    def eager_load! = @eager_loaded = true
  end

  setup do
    @main = Object.new
    @out = StringIO.new
  end

  test ".drain_prompt_segments moves builder-registered segments into Prompt in order" do
    Partitia::Dev.console do |c|
      c.prompt_segment(color: :blue) { "one" }
      c.prompt_segment { "two" }
    end

    Console.drain_prompt_segments

    registry = Console::Prompt.segment_registry

    assert_equal [ :blue, nil ], registry.map { |s| s[:color] }
    assert_equal %w[one two], registry.map { |s| s[:body].call }
    assert_empty Partitia::Dev.prompt_segments
  end

  test ".wire wires every registry onto the console main, and says how many shortcuts there are" do
    cleanup = proc { :cleaned }
    Partitia::Dev.console do |c|
      c.namespace(DevFixtures::Chorus, "c")
      c.model(DevFixtures::Tenant, "t")
      c.command(:hello) { |who = "world"| "hi #{who}" }
      c.before_reset(&cleanup)
      c.reset_task "okf:sync"
    end

    plan = Console.wire(@main, out: @out)

    assert_kind_of Console::ConsoleMethods, @main
    assert_same DevFixtures::Chorus::Agent, @main.ca
    assert_same DevFixtures::Chorus::Source, @main.cso
    assert_same DevFixtures::Tenant, @main.tt
    assert_equal "hi acme", @main.hello("acme")
    assert_equal [ "okf:sync" ], @main.project_reset_tasks
    assert_equal [ cleanup ], @main.instance_variable_get(:@before_project_reset_hooks)
    assert_equal "shortcuts: #{plan.size} models, type `shortcuts`\n", @out.string
    assert_equal 6, plan.size
  end

  test ".wire loads each registered namespace with the main autoloader, never the whole app" do
    autoloader = FakeAutoloader.new
    application = FakeApplication.new
    rails = Struct.new(:autoloaders, :application).new(Struct.new(:main).new(autoloader), application)
    @main.extend(Console::ConsoleMethods)
    @main.define_singleton_method(:install_reload_memo_clear!) { nil }
    Partitia::Dev.console do |c|
      c.namespace(DevFixtures::Chorus, "c")
      c.namespace(DevFixtures::Curry, "u")
    end

    with_const(:Rails, rails) { Console.wire(@main, out: @out) }

    assert_equal [ DevFixtures::Chorus, DevFixtures::Curry ], autoloader.loaded
    assert_not application.eager_loaded
  end

  test ".wire prints nothing when there are no shortcuts" do
    Console.wire(@main, out: @out)

    assert_empty @out.string
  end

  test ".setup! makes the app's console partitia-dev's IRB console, unless the app has its own" do
    config = Struct.new(:console).new
    app = Struct.new(:config).new(config)

    Console.setup!(app)

    assert_kind_of Console::IRBConsole, config.console
    assert_kind_of Rails::Console::IRBConsole, config.console

    own = Object.new
    config.console = own
    Console.setup!(app)

    assert_same own, config.console
  end

  test "IRBConsole puts the contributed segments (%P) after Rails' env in the prompt" do
    require "irb"
    console = Console::IRBConsole.allocate

    with_const(:Rails, Struct.new(:env).new("development")) do
      assert console.colorized_env.end_with?("%P")
      assert_includes console.colorized_env, "dev"
    end
  end
end
