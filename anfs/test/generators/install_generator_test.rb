require "test_helper"
require "rails/generators"
require "generators/partitia/anfs/install/install_generator"
require "tmpdir"
require "yaml"

class Partitia::Anfs::Generators::InstallGeneratorTest < ActiveSupport::TestCase
  # A shell that fails the test instead of prompting (§5: asks nothing)
  class NoPromptShell < Thor::Shell::Basic
    %i[ask yes? no? file_collision].each do |m|
      define_method(m) { |*args| raise "generator prompted: #{m} #{args.first}" }
    end
  end

  setup do
    @root = Dir.mktmpdir("anfs-install")
    FileUtils.mkdir_p(File.join(@root, "config"))
  end

  teardown { FileUtils.remove_entry(@root) }

  def read(path) = File.read(File.join(@root, path))

  def run_generator
    out = StringIO.new
    original = $stdout
    $stdout = out
    Partitia::Anfs::Generators::InstallGenerator.start([], destination_root: @root, shell: NoPromptShell.new)
    out.string
  ensure
    $stdout = original
  end

  def snapshot = Dir.glob("**/*", base: @root).sort.to_h { |f| [ f, File.file?(File.join(@root, f)) ? read(f) : :dir ] }

  test "writes config/partitia_anfs.yml: read, every environment, no url and no token" do
    out = run_generator
    yaml = YAML.safe_load(read("config/partitia_anfs.yml"), aliases: true)

    assert_equal %w[default development production test], yaml.keys.sort
    assert_equal "read", yaml["production"]["grant"]
    refute_match(/^\s*(url|token):/, read("config/partitia_anfs.yml"))
    assert_match(/partitia-anfs installed/, out)
    assert_match(/writes: grant: write/, out)
  end

  test "a second run changes nothing and asks nothing" do
    run_generator
    before = snapshot
    out = run_generator

    assert_equal before, snapshot
    assert_match(/skip.*partitia_anfs.yml exists/, out)
  end

  test "an app's own partitia_anfs.yml is left as it is" do
    File.write(File.join(@root, "config/partitia_anfs.yml"), "production:\n  url: unix:///x\n")
    run_generator

    assert_equal "production:\n  url: unix:///x\n", read("config/partitia_anfs.yml")
  end
end
