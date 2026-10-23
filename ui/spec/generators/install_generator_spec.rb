require "rails_helper"
require "rails/generators"
require "generators/partitia/ui/install/install_generator"

RSpec.describe Partitia::Ui::Generators::InstallGenerator do
  let(:root) { Pathname.new(Dir.mktmpdir) }
  let(:routes) { root.join("config/routes.rb") }

  before do
    routes.dirname.mkpath
    routes.write("Rails.application.routes.draw do\nend\n")
  end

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

  it "mounts the engine at /console and prints the entry points" do
    output = run_generator

    expect(routes.read).to include(%(mount Partitia::Ui::Engine => "/console"))
    expect(output).to include("/console/tenants", "platform_console_guard")
  end

  it "changes nothing on a second run" do
    run_generator
    before = routes.read

    output = run_generator

    expect(routes.read).to eq(before)
    expect(output).to match(/skip.*already mounts/)
  end
end
