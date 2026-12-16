require "test_helper"
require "rails/generators"
require "generators/partitia/iam/install/install_generator"

class Partitia::Iam::Generators::InstallGeneratorTest < ActiveSupport::TestCase
  setup do
    @root = Pathname.new(Dir.mktmpdir)
    @initializer = @root.join("config/initializers/partitia_iam.rb")
  end

  teardown { FileUtils.rm_rf(@root) }

  def run_generator
    out, _err = capture_io do
      Partitia::Iam::Generators::InstallGenerator.start([], destination_root: @root.to_s)
    end
    out
  end

  def database_yml(body)
    @root.join("config").mkpath
    @root.join("config/database.yml").write(body)
  end

  test "writes the initializer naming the partitia_iam credentials key" do
    run_generator

    assert_includes @initializer.read, "#     partitia_iam:\n#       hmac_key:"
    assert_no_match(/^#\s+iam:$/, @initializer.read)
  end

  test "pins a freshly minted account handle in a single-tenant app" do
    run_generator

    handle = @initializer.read[/c\.account_handle \|\|= "(\w+)"/, 1]

    assert_match Partitia::Iam::Handle::FORMAT, handle
    assert_nothing_raised { load @initializer.to_s }
  end

  test "pins no account handle under partitia-tenanted, whose tenant's handle is the account's" do
    Partitia.const_set(:Tenanted, Module.new)

    output = run_generator

    assert_no_match(/^Partitia::Iam\.configure/, @initializer.read)
    assert_not_includes output, "Pin the account handle"
  ensure
    Partitia.send(:remove_const, :Tenanted)
  end

  test "asks an app whose initializer pins no handle to pin one" do
    @root.join("config/initializers").mkpath
    @initializer.write("#   c.account_handle = \"single\"\n")

    output = run_generator

    assert_includes output, "Pin the account handle"
    assert_includes output, "PARTITIA_IAM_ACCOUNT_HANDLE"
  end

  test "copies no migrations" do
    run_generator

    assert_not @root.join("db/migrate").exist?
  end

  test "changes nothing and asks nothing on a second run" do
    run_generator
    @initializer.write("# edited by the host\n")

    output = Thor::LineEditor.stub(:readline, ->(*) { flunk "asked the host a question" }) { run_generator }

    assert_equal "# edited by the host\n", @initializer.read
    assert_match(/skip.*partitia_iam\.rb exists/, output)
  end

  test "tells the host to run partitia:support:install when database.yml lacks the registry" do
    database_yml("development:\n  database: storage/development.sqlite3\n")

    assert_includes run_generator, "partitia:support:install"
  end

  test "does not ask for partitia:support:install when database.yml reads the registry" do
    database_yml("development:\n  migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:primary) %>\n")

    output = run_generator

    assert_not_includes output, "partitia:support:install"
    assert_match(/ok.*Partitia::Support\.migrations_paths/, output)
  end

  test "prints what the host still has to do" do
    output = run_generator

    [ "PARTITIA_IAM_HMAC_KEY", "credentials.partitia_iam.hmac_key", "include Partitia::Iam::Authenticatable",
      "before_action :require_authentication", "PARTITIA_URN_PARTITION" ].each do |text|
      assert_includes output, text
    end
  end

  test "points the first sign-in at cnfs bootstrap and LOGIN_URL" do
    output = run_generator

    [ "cnfs bootstrap", "LOGIN_URL", "partitia:iam:bootstrap", "URL=<app URL>" ].each do |text|
      assert_includes output, text
    end
    assert_not_includes output, "link_token=<it>"
  end
end
