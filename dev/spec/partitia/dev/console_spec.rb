RSpec.describe Partitia::Dev::Console do
  describe ".drain_prompt_segments" do
    it "moves builder-registered segments into Prompt in order" do
      Partitia::Dev.console do |c|
        c.prompt_segment(color: :blue) { "one" }
        c.prompt_segment { "two" }
      end

      described_class.drain_prompt_segments

      registry = Partitia::Dev::Console::Prompt.segment_registry
      expect(registry.map { |s| s[:color] }).to eq([ :blue, nil ])
      expect(registry.map { |s| s[:body].call }).to eq(%w[one two])
      expect(Partitia::Dev.prompt_segments).to be_empty
    end
  end

  describe ".wire" do
    let(:main) { Object.new }
    let(:out) { StringIO.new }

    it "wires every registry onto the console main, and says how many shortcuts there are" do
      cleanup = proc { :cleaned }
      Partitia::Dev.console do |c|
        c.namespace(DevFixtures::Chorus, "c")
        c.model(DevFixtures::Tenant, "t")
        c.command(:hello) { |who = "world"| "hi #{who}" }
        c.before_reset(&cleanup)
        c.reset_task "okf:sync"
      end

      plan = described_class.wire(main, out: out)

      expect(main).to be_a(Partitia::Dev::Console::ConsoleMethods)
      expect(main.ca).to be(DevFixtures::Chorus::Agent)
      expect(main.cso).to be(DevFixtures::Chorus::Source)
      expect(main.tt).to be(DevFixtures::Tenant)
      expect(main.hello("acme")).to eq("hi acme")
      expect(main.project_reset_tasks).to eq([ "okf:sync" ])
      expect(main.instance_variable_get(:@before_project_reset_hooks)).to eq([ cleanup ])
      expect(out.string).to eq("shortcuts: #{plan.size} models, type `shortcuts`\n")
      expect(plan.size).to eq(6)
    end

    it "loads each registered namespace with the main autoloader, never the whole app" do
      autoloader = double("autoloader")
      application = double("application")
      stub_const("Rails", double("Rails", autoloaders: double("autoloaders", main: autoloader), application: application))
      main.extend(Partitia::Dev::Console::ConsoleMethods)
      allow(main).to receive(:install_reload_memo_clear!)
      expect(autoloader).to receive(:eager_load_namespace).with(DevFixtures::Chorus)
      expect(autoloader).to receive(:eager_load_namespace).with(DevFixtures::Curry)
      expect(application).not_to receive(:eager_load!)
      Partitia::Dev.console do |c|
        c.namespace(DevFixtures::Chorus, "c")
        c.namespace(DevFixtures::Curry, "u")
      end

      described_class.wire(main, out: out)
    end

    it "prints nothing when there are no shortcuts" do
      described_class.wire(main, out: out)

      expect(out.string).to be_empty
    end
  end

  describe ".setup!" do
    it "makes the app's console partitia-dev's IRB console, unless the app has its own" do
      config = Struct.new(:console).new
      app = double("app", config: config)

      described_class.setup!(app)
      expect(config.console).to be_a(Partitia::Dev::Console::IRBConsole)
      expect(config.console).to be_a(Rails::Console::IRBConsole)

      own = Object.new
      config.console = own
      described_class.setup!(app)
      expect(config.console).to be(own)
    end
  end

  describe Partitia::Dev::Console::IRBConsole do
    it "puts the contributed segments (%P) after Rails' env in the prompt" do
      stub_const("Rails", double("Rails", env: "development"))
      require "irb"
      console = described_class.allocate

      expect(console.colorized_env).to end_with("%P")
      expect(console.colorized_env).to include("dev")
    end
  end
end
