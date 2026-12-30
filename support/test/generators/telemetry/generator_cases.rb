# partitia:support:telemetry's cases, run in their own process by telemetry_generator_test.rb:
# Rails' generators define Rails, and the suite runs without it.
require "test_helper"
require "tmpdir"
require "rails/generators"
require "generators/partitia/support/telemetry/telemetry_generator"

class Partitia::Support::TelemetryGeneratorCases < ActiveSupport::TestCase
  Generator = Partitia::Support::Generators::TelemetryGenerator

  # `bundle add` is the one side effect outside the destination; record it and
  # mimic its Gemfile edit so the second run sees the gems.
  class RecordingGenerator < Generator
    source_root Generator.source_root

    class << self
      attr_accessor :bundle_adds
    end

    private

    def bundle_add(names)
      self.class.bundle_adds << "bundle add #{names.join(" ")}"
      File.open(File.join(destination_root, "Gemfile"), "a") { |f| names.each { |n| f.puts %(gem "#{n}") } }
    end

    def bundle_install = self.class.bundle_adds << "bundle install"
  end

  # A shell that records any question put to the user.
  class RecordingShell < Thor::Shell::Basic
    attr_reader :questions

    def initialize(...)
      super
      @questions = []
    end

    def ask(statement, *) = (questions << statement) && ""
    def yes?(statement, *) = (questions << statement) && false
  end

  setup do
    @root = Dir.mktmpdir
    RecordingGenerator.bundle_adds = []
    File.write(File.join(@root, "Gemfile"), %(source "https://rubygems.org"\ngem "rails"\n))
  end

  teardown { FileUtils.remove_entry(@root) }

  test "adds the SDK, exporter and sentry-rails, and writes both initializers" do
    output = generate

    assert_equal [ "bundle add #{Generator::GEMS.join(" ")}" ], commands
    %w[opentelemetry-instrumentation-rack opentelemetry-instrumentation-action_pack
       opentelemetry-instrumentation-action_view opentelemetry-instrumentation-active_job
       opentelemetry-instrumentation-net_http opentelemetry-instrumentation-active_record].each { |gem| assert_includes Generator::GEMS, gem }
    assert_includes read("config/initializers/opentelemetry.rb"), "Partitia::Support::Telemetry::Config"
    assert_includes read("config/initializers/opentelemetry.rb"), "sdk_traces_endpoint"
    assert_includes read("config/initializers/sentry.rb"), "error_reporting?"
    assert_includes read("config/initializers/sentry.rb"), "Sentry.init"
    assert_includes output, "pcm up telemetry glitchtip"
    assert_includes output, "PARTITIA_TELEMETRY_ERROR_DSN"
  end

  test "configures the resource and jobs, HTTP and db tracing behind their settings" do
    generate

    initializer = read("config/initializers/opentelemetry.rb")

    assert_includes initializer, "telemetry.sdk_resource_attributes"
    assert_includes initializer, "if Partitia::Support::Telemetry::Config.jobs_tracing"
    assert_includes initializer, %(c.use "OpenTelemetry::Instrumentation::ActiveJob", propagation_style: :child)
    assert_includes initializer, %(c.use "OpenTelemetry::Instrumentation::Net::HTTP")
    assert_includes initializer, "if Partitia::Support::Telemetry::Config.db_tracing"
  end

  test "the initializers it writes, and those it upgrades, are valid Ruby" do
    generate
    %w[opentelemetry sentry].each do |name|
      RubyVM::InstructionSequence.compile(read("config/initializers/#{name}.rb"))
    end

    install_before_rack_tracing
    generate
    RubyVM::InstructionSequence.compile(read("config/initializers/opentelemetry.rb"))
  end

  test "tags each error with the OpenTelemetry trace id (before_send)" do
    generate

    sentry = read("config/initializers/sentry.rb")

    assert_includes sentry, "config.before_send = lambda"
    assert_includes sentry, "event.tags[:otel_trace_id] = trace_id"
  end

  test "upgrading a sentry.rb without the trace id injects it into its Sentry.init block, once" do
    install_before_rack_tracing
    File.write(File.join(@root, "config/initializers/sentry.rb"), "Sentry.init do |sentry|\n  sentry.dsn = nil\nend\n")

    output = generate

    assert_includes read("config/initializers/sentry.rb"), "sentry.before_send = lambda"
    assert_includes output, "sentry.rb: the trace id on errors"
    before = read("config/initializers/sentry.rb")
    generate

    assert_equal before, read("config/initializers/sentry.rb")
  end

  # sentry-rails leaves it off: without it Rails.error.report never reaches GlitchTip
  test "subscribes Sentry to the Rails error reporter" do
    generate

    assert_includes read("config/initializers/sentry.rb"), "config.rails.register_error_subscriber = true"
  end

  test "writes no endpoint or DSN literal into the app" do
    generate

    initializers = read("config/initializers/opentelemetry.rb") + read("config/initializers/sentry.rb")
    code = initializers.lines.grep_v(/^\s*#/).join

    refute_match %r{https?://}, code
    refute_includes code, "ENV"
  end

  test "adds only the gems that are missing" do
    File.write(File.join(@root, "Gemfile"), %(gem "opentelemetry-sdk"\ngem 'sentry-rails', "~> 5"\n))

    generate

    assert_equal [ "bundle add #{(Generator::GEMS - %w[opentelemetry-sdk sentry-rails]).join(" ")}" ], commands
  end

  test "changes nothing and asks nothing on a second run" do
    generate
    commands.clear
    File.write(File.join(@root, "config/initializers/sentry.rb"), "# edited by the app\n")
    snapshot = tree
    shell = RecordingShell.new

    output = generate(shell:)

    assert_empty shell.questions
    assert_empty commands
    assert_equal snapshot, tree
    assert_includes output, "skip"
    assert_includes output, "identical"
  end

  test "wires the request instrumentation behind rack_tracing in the SDK configure block" do
    generate

    initializer = read("config/initializers/opentelemetry.rb")

    assert_includes initializer, "if Partitia::Support::Telemetry::Config.rack_tracing"
    assert_includes initializer, %(c.use "OpenTelemetry::Instrumentation::Rack")
    assert_includes initializer, %(c.use "OpenTelemetry::Instrumentation::ActionPack")
    assert_operator initializer.index("rack_tracing\n"), :>, initializer.index("OpenTelemetry::SDK.configure")
  end

  # Upgrading an app installed before rack_tracing

  GEMS_BEFORE = %w[opentelemetry-sdk opentelemetry-exporter-otlp sentry-rails].freeze
  OLD_INITIALIZER = <<~RUBY
    require "opentelemetry/sdk"

    OpenTelemetry::SDK.configure do |config|
      config.service_name = "shop"
    end
  RUBY

  test "upgrading adds the instrumentation gems and injects the block into the app's configure block, once" do
    install_before_rack_tracing

    output = generate

    assert_equal [ "bundle add #{(Generator::GEMS - GEMS_BEFORE).join(" ")}" ], commands
    initializer = read("config/initializers/opentelemetry.rb")

    assert initializer.start_with?(OLD_INITIALIZER.lines.first(3).join)
    assert_includes initializer, %(config.use "OpenTelemetry::Instrumentation::Rack")
    assert_includes initializer, %(config.use "OpenTelemetry::Instrumentation::ActiveJob", propagation_style: :child)
    refute_includes initializer, "c.use"
    assert_includes output, "opentelemetry-instrumentation-rack"
    assert_includes output, "opentelemetry.rb: request tracing"

    commands.clear
    output = generate

    assert_empty commands
    assert_equal initializer, read("config/initializers/opentelemetry.rb")
    assert_includes output, "Nothing added"
  end

  test "upgrading says what to add when the configure block is not where it expects" do
    install_before_rack_tracing
    File.write(File.join(@root, "config/initializers/opentelemetry.rb"), "# configured elsewhere\n")

    output = generate

    assert_equal "# configured elsewhere\n", read("config/initializers/opentelemetry.rb")
    assert_includes output, "manual"
    assert_includes output, %(c.use "OpenTelemetry::Instrumentation::Rack")
  end

  # An app made with partitia-telemetry (support D7)

  test "upgrading from partitia-telemetry renames the constant in its initializers and drops the gem" do
    File.write(File.join(@root, "Gemfile"), (Generator::GEMS.map { |g| %(gem "#{g}"\n) } + [ %(gem "partitia-telemetry", path: "x"\n) ]).join)
    FileUtils.mkdir_p(File.join(@root, "config/initializers"))
    File.write(File.join(@root, "config/initializers/opentelemetry.rb"), "telemetry = Partitia::Telemetry::Config\n# rack_tracing\nPartitia::Telemetry.install!\n")
    File.write(File.join(@root, "config/initializers/sentry.rb"), "if Partitia::Telemetry::Config.error_reporting?\nend\n")

    output = generate

    assert_equal "telemetry = Partitia::Support::Telemetry::Config\n# rack_tracing\nPartitia::Support::Telemetry.install!\n", read("config/initializers/opentelemetry.rb")
    assert_includes read("config/initializers/sentry.rb"), "Partitia::Support::Telemetry::Config.error_reporting?"
    refute_includes read("Gemfile"), "partitia-telemetry"
    assert_includes output, "partitia-telemetry removed"
    assert_equal [ "bundle install" ], commands
  end

  # A gem's extconf.rb would load bundler/setup from RUBYOPT, and stop on the gem being installed
  test "bundles outside this process's bundle, which a gem built from source could not load" do
    generator = Generator.new([], {}, destination_root: @root)
    seen = []
    generator.define_singleton_method(:run) { |command| seen << [ command, ENV["RUBYOPT"].to_s, ENV["BUNDLE_PATH"] ] }
    before = ENV.to_h
    ENV["RUBYOPT"] = "-rbundler/setup"
    Bundler.stub(:original_env, before.merge("RUBYOPT" => "", "BUNDLE_PATH" => "/gems")) do
      generator.send(:bundle_add, %w[a b])
      generator.send(:bundle_install)
    end

    assert_equal [ [ "bundle add a b", "", "/gems" ], [ "bundle install", "", "/gems" ] ], seen
  ensure
    ENV.replace(before)
  end

  private

  def commands = RecordingGenerator.bundle_adds

  def generate(**config)
    out = StringIO.new
    $stdout = out
    RecordingGenerator.start([], destination_root: @root, **config)
    out.string
  ensure
    $stdout = STDOUT
  end

  def read(path) = File.read(File.join(@root, path))

  def tree = Dir.glob("**/*", base: @root).sort.to_h { |f| [ f, File.file?(File.join(@root, f)) && read(f) ] }

  def install_before_rack_tracing
    File.write(File.join(@root, "Gemfile"), GEMS_BEFORE.map { |g| %(gem "#{g}"\n) }.join)
    FileUtils.mkdir_p(File.join(@root, "config/initializers"))
    File.write(File.join(@root, "config/initializers/opentelemetry.rb"), OLD_INITIALIZER)
    File.write(File.join(@root, "config/initializers/sentry.rb"), "# the app's\n")
  end
end
