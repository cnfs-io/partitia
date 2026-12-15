require "rails_helper"
require "rails/generators"
require "generators/partitia/ui/install/install_generator"

RSpec.describe Partitia::Ui::Generators::InstallGenerator do
  let(:root) { Pathname.new(Dir.mktmpdir) }
  let(:routes) { root.join("config/routes.rb") }
  let(:tailwind) { root.join("app/assets/tailwind/application.css") }

  before do
    routes.dirname.mkpath
    routes.write("Rails.application.routes.draw do\nend\n")
    # ruby_ui:component writes into Rails.root (the dummy); here it makes the folders
    generated = self.generated = []
    allow_any_instance_of(described_class).to receive(:generate_ruby_ui_components) do |_generator, names|
      generated << names
      names.each { |name| root.join("app/components/ruby_ui", name.underscore).mkpath }
    end
  end

  attr_accessor :generated

  after { FileUtils.rm_rf(root) }

  def run_generator
    out = StringIO.new
    original = $stdout
    $stdout = out
    described_class.start([], destination_root: root.to_s)
    out.string
  ensure
    $stdout = original
  end

  def tree = Dir.glob("**/*", base: root).sort.to_h { |f| [ f, root.join(f).file? ? root.join(f).read : :dir ] }

  it "mounts the engine at /console and prints the entry points" do
    output = run_generator

    expect(routes.read).to include(%(mount Partitia::Ui::Engine => "/console"))
    expect(output).to include("/console/tenants", "platform_console_guard")
  end

  it "sets up Phlex (fudge's) and RubyUI with top-level namespaces" do
    run_generator

    expect(root.join("config/initializers/phlex.rb").read).to include("module Views", "namespace: namespace")
    expect(root.join("app/components/base.rb").read).to include("class Components::Base < Phlex::HTML", "include RubyUI")
    expect(root.join("app/views/base.rb").read).to include("class Views::Base < Components::Base")
    expect(root.join("config/initializers/ruby_ui.rb").read).to include(%("ruby_ui" => "RubyUI"), "collapse")
    expect(root.join("app/components/ruby_ui/base.rb").read).to include("class Base < Phlex::HTML", "TailwindMerge")
    expect(root.join("config/initializers/partitia_ui.rb").read).to include("Partitia::Ui.sign_out_path")
  end

  it "adds the RubyUI components the screens use, through ruby_ui:component, only those missing" do
    root.join("app/components/ruby_ui/button").mkpath

    run_generator
    run_generator

    expect(generated).to eq([ %w[Alert Badge Card DataTable Form Input Link NativeSelect Table Typography] ])
  end

  it "writes partitia-ui's Stimulus controllers into an app with Stimulus, and keeps the app's copy" do
    root.join("app/javascript/controllers").mkpath
    root.join("app/javascript/controllers/application.js").write("// stimulus\n")
    root.join("config/importmap.rb").write("pin \"application\"\n")
    controller = root.join("app/javascript/controllers/partitia_ui/list_filters_controller.js")

    output = run_generator

    expect(controller.read).to include("requestSubmit()", "static targets = [\"apply\"]")
    expect(output).not_to include("Stimulus: the app has none")
    controller.write("// mine\n")
    run_generator
    expect(controller.read).to eq("// mine\n")
  end

  it "says Stimulus is left to do when the app has none" do
    output = run_generator

    expect(output).to include("Stimulus: the app has none", "stimulus:install")
    expect(root.join("app/javascript/controllers/partitia_ui")).not_to exist
  end

  it "adds partitia-ui's sources and the design tokens to the app's Tailwind" do
    tailwind.dirname.mkpath
    tailwind.write(%(@import "tailwindcss";\n))

    output = run_generator

    css = tailwind.read
    expect(css).to start_with(%(@import "tailwindcss";\n))
    expect(css.index(%(@import "../builds/tailwind/partitia_ui";))).to be < css.index("--background")
    expect(css).to include("--primary: oklch(0.205 0 0);", ".dark {", "@theme inline", "--radius: 0.625rem;")
    expect(output).not_to include("Tailwind: the app has none")
  end

  it "keeps tokens the app already defines" do
    tailwind.dirname.mkpath
    tailwind.write(%(@import "tailwindcss";\n:root { --primary: red; }\n))

    output = run_generator

    expect(tailwind.read).not_to include("partitia-ui: design tokens")
    expect(output).to match(/keep.*defines its own design tokens/)
  end

  it "says what is left: Tailwind when the app has none, the layout when it lacks the shell" do
    output = run_generator

    expect(output).to include("Left to do:", "bundle add tailwindcss-rails", "render Partitia::Ui::Shell")
  end

  it "leaves the app's own files alone and changes nothing on a second run" do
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

    expect(tree).to eq(before)
    expect(root.join("config/initializers/phlex.rb").read).to eq("# mine\n")
    expect(output).to match(/skip.*already mounts/)
    expect(output).not_to include("Left to do:")
  end
end
