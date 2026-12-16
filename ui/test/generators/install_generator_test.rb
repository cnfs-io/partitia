require "test_helper"
require "rails/generators"
require "generators/partitia/ui/install/install_generator"

class Partitia::Ui::Generators::InstallGeneratorTest < ActiveSupport::TestCase
  GENERATOR = Partitia::Ui::Generators::InstallGenerator

  setup do
    @root = Pathname.new(Dir.mktmpdir)
    @generated = []
    routes.dirname.mkpath
    routes.write("Rails.application.routes.draw do\nend\n")
  end

  teardown { FileUtils.rm_rf(@root) }

  attr_reader :root, :generated

  def routes = root.join("config/routes.rb")

  def tailwind = root.join("app/assets/tailwind/application.css")

  # ruby_ui:component writes into Rails.root (the dummy); here it records the names and makes the folders
  def run_generator
    original_new = GENERATOR.method(:new)
    generated, root = self.generated, self.root
    record = ->(names, **) do
      generated << names
      names.each { |name| root.join("app/components/ruby_ui", name.underscore).mkpath }
    end
    build = ->(*args) do
      original_new.call(*args).tap { |generator| generator.define_singleton_method(:generate_ruby_ui_components, &record) }
    end

    out = StringIO.new
    original = $stdout
    $stdout = out
    GENERATOR.stub(:new, build) { GENERATOR.start([], destination_root: root.to_s) }
    out.string
  ensure
    $stdout = original
  end

  def tree = Dir.glob("**/*", base: root).sort.to_h { |f| [ f, root.join(f).file? ? root.join(f).read : :dir ] }

  test "mounts the engine at /console and prints the entry points" do
    output = run_generator

    assert_includes routes.read, %(mount Partitia::Ui::Engine => "/console")
    assert_includes output, "/console/tenants"
    assert_includes output, "platform_console_guard"
  end

  test "sets up Phlex (fudge's) and RubyUI with top-level namespaces" do
    run_generator

    {
      "config/initializers/phlex.rb" => [ "module Views", "namespace: namespace" ],
      "app/components/base.rb" => [ "class Components::Base < Phlex::HTML", "include RubyUI" ],
      "app/views/base.rb" => [ "class Views::Base < Components::Base" ],
      "config/initializers/ruby_ui.rb" => [ %("ruby_ui" => "RubyUI"), "collapse" ],
      "app/components/ruby_ui/base.rb" => [ "class Base < Phlex::HTML", "TailwindMerge" ],
      "config/initializers/partitia_ui.rb" => [ "Partitia::Ui.sign_out_path" ]
    }.each do |file, texts|
      content = root.join(file).read

      texts.each { |text| assert_includes content, text, file }
    end
  end

  test "adds the RubyUI components the screens use, through ruby_ui:component, only those missing" do
    root.join("app/components/ruby_ui/button").mkpath

    run_generator
    run_generator

    assert_equal [ %w[Alert Badge Card DataTable Form Input Link NativeSelect Table Textarea Typography] ], generated
  end

  test "writes partitia-ui's Stimulus controllers into an app with Stimulus, and keeps the app's copy" do
    root.join("app/javascript/controllers").mkpath
    root.join("app/javascript/controllers/application.js").write("// stimulus\n")
    root.join("config/importmap.rb").write("pin \"application\"\n")
    controller = root.join("app/javascript/controllers/partitia_ui/list_filters_controller.js")

    output = run_generator

    assert_includes controller.read, "requestSubmit()"
    assert_includes controller.read, "static targets = [\"apply\"]"
    refute_includes output, "Stimulus: the app has none"
    controller.write("// mine\n")
    run_generator

    assert_equal "// mine\n", controller.read
  end

  test "says Stimulus is left to do when the app has none" do
    output = run_generator

    assert_includes output, "Stimulus: the app has none"
    assert_includes output, "stimulus:install"
    refute_path_exists root.join("app/javascript/controllers/partitia_ui")
  end

  test "adds partitia-ui's sources and the design tokens to the app's Tailwind" do
    tailwind.dirname.mkpath
    tailwind.write(%(@import "tailwindcss";\n))

    output = run_generator

    css = tailwind.read

    assert css.start_with?(%(@import "tailwindcss";\n))
    assert_operator css.index(%(@import "../builds/tailwind/partitia_ui";)), :<, css.index("--background")
    [ "--primary: oklch(0.205 0 0);", ".dark {", "@theme inline", "--radius: 0.625rem;" ].each { |text| assert_includes css, text }
    refute_includes output, "Tailwind: the app has none"
  end

  test "keeps tokens the app already defines" do
    tailwind.dirname.mkpath
    tailwind.write(%(@import "tailwindcss";\n:root { --primary: red; }\n))

    output = run_generator

    refute_includes tailwind.read, "partitia-ui: design tokens"
    assert_match(/keep.*defines its own design tokens/, output)
  end

  test "says what is left: Tailwind when the app has none, the layout when it lacks the shell" do
    output = run_generator

    [ "Left to do:", "bundle add tailwindcss-rails", "render Partitia::Ui::Shell" ].each { |text| assert_includes output, text }
  end

  test "leaves the app's own files alone and changes nothing on a second run" do
    tailwind.dirname.mkpath
    tailwind.write(%(@import "tailwindcss";\n))
    root.join("app/views/layouts").mkpath
    root.join("app/views/layouts/application.rb").write("render Partitia::Ui::Shell.new\n")
    root.join("config/initializers").mkpath
    root.join("config/initializers/phlex.rb").write("# mine\n")
    root.join("app/javascript/controllers").mkpath
    root.join("app/javascript/controllers/application.js").write("// stimulus\n")
    root.join("config/importmap.rb").write("pin \"application\"\n")

    run_generator
    before = tree
    output = run_generator

    assert_equal before, tree
    assert_equal "# mine\n", root.join("config/initializers/phlex.rb").read
    assert_match(/skip.*already mounts/, output)
    refute_includes output, "Left to do:"
  end
end
