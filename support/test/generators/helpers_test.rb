require "test_helper"
require "tmpdir"
require "fileutils"
require "partitia/support/generators/helpers"

# The installers' shared helpers, on a stand-in for a generator (destination_root, say,
# say_status): the suite runs without Rails.
class Partitia::Support::Generators::HelpersTest < ActiveSupport::TestCase
  class Installer
    include Partitia::Support::Generators::Helpers

    attr_reader :destination_root, :said

    def initialize(root)
      @destination_root = root
      @said = []
    end

    def say(message, color = nil) = @said << [ message, color ]

    def say_status(status, message, color = nil) = @said << [ "#{status} #{message}", color ]

    public :exist?, :read, :file_matches?, :locked?, :left, :print_left, :migrations_registry?, :check_migrations_registry, :check_actor_seams
  end

  setup do
    @root = Dir.mktmpdir("helpers")
    @installer = Installer.new(@root)
  end

  teardown { FileUtils.rm_rf(@root) }

  def write(rel, content)
    FileUtils.mkdir_p(File.dirname(File.join(@root, rel)))
    File.write(File.join(@root, rel), content)
  end

  def output = @installer.said.map(&:first).join("\n")

  test "reads the host's files under destination_root" do
    write "config/routes.rb", "mount Appwork::Crm::Engine\n"

    assert @installer.exist?("config/routes.rb")
    refute @installer.exist?("config/nope.rb")
    assert @installer.file_matches?("config/routes.rb", /Appwork::Crm/)
    refute @installer.file_matches?("config/nope.rb", /x/)
  end

  test "locked? reads the host's Gemfile.lock" do
    write "Gemfile.lock", "GEM\n  specs:\n    tailwindcss-rails (4.3.0)\n      railties\n"

    assert @installer.locked?("tailwindcss-rails")
    refute @installer.locked?("railties") # a dependency line, not a locked gem
    refute @installer.locked?("turbo-rails")
  end

  test "prints what is left, nothing when nothing is" do
    @installer.print_left

    assert_empty @installer.said

    @installer.left << "one" << "two"
    @installer.print_left

    assert_equal [ [ "Left to do:", :yellow ], [ "  - one", :yellow ], [ "  - two", :yellow ] ], @installer.said
  end

  test "the migrations registry: wired" do
    write "config/database.yml", "default:\n  migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:primary) %>\n"

    assert @installer.check_migrations_registry
    assert_empty @installer.left
    assert_match(/ok config\/database.yml reads Partitia::Support.migrations_paths_yaml/, output)
  end

  test "the migrations registry: the old form and none leave partitia:support:install" do
    write "config/database.yml", "default:\n  migrations_paths: <%= Partitia::Support.migrations_paths[:primary] %>\n"

    refute @installer.check_migrations_registry
    assert_match(/old config\/database.yml reads Partitia::Support.migrations_paths\[:scope\]/, output)

    write "config/database.yml", "default:\n  adapter: sqlite3\n"

    refute @installer.check_migrations_registry
    assert_match(/missing config\/database.yml/, output)
    assert_equal 2, @installer.left.count { |step| step.include?("partitia:support:install") }
  end

  test "the actor seams: asks for who acts and the sign-in link until an initializer sets them" do
    write "Gemfile.lock", "GEM\n  specs:\n    partitia-cognito (0.1.0)\n"
    @installer.check_actor_seams

    assert_equal 2, @installer.left.size
    assert_match(/Partitia::Support.current_actor/, @installer.left.first)
    assert_match(/Partitia::Support.sign_in_path/, @installer.left.last)

    write "config/initializers/partitia_support.rb", "Partitia::Support.current_actor = ->(c) { c.me }\nPartitia::Support.sign_in_path = ->(c) { \"/in\" }\n"
    @installer.left.clear
    @installer.check_actor_seams

    assert_empty @installer.left
  end

  test "the actor seams: with partitia-iam the default actor is right; no cognito, no link asked" do
    write "Gemfile.lock", "GEM\n  specs:\n    partitia-iam (0.1.0)\n"
    @installer.check_actor_seams

    assert_empty @installer.left
  end
end
