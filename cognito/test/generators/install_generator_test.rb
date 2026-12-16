require "test_helper"
require "rails/generators"
require "generators/partitia/cognito/install/install_generator"
require "tmpdir"
require "yaml"

class Partitia::Cognito::Generators::InstallGeneratorTest < ActiveSupport::TestCase
  # A shell that fails the test instead of prompting (§5: asks nothing).
  class NoPromptShell < Thor::Shell::Basic
    %i[ask yes? no? file_collision].each do |m|
      define_method(m) { |*args| raise "generator prompted: #{m} #{args.first}" }
    end
  end

  FILTER_LOGGING = <<~RUBY.freeze
    # Be sure to restart your server when you modify this file.
    Rails.application.config.filter_parameters += [
      :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc
    ]
  RUBY

  setup do
    @root = Dir.mktmpdir("cognito-install")
    FileUtils.mkdir_p(File.join(@root, "config/initializers"))
    File.write(File.join(@root, "config/routes.rb"), "Rails.application.routes.draw do\nend\n")
  end

  teardown { FileUtils.remove_entry(@root) }

  def write(path, content) = File.write(File.join(@root, path), content)
  def read(path) = File.read(File.join(@root, path))

  def run_generator(args = [])
    out = StringIO.new
    original = $stdout
    $stdout = out
    Partitia::Cognito::Generators::InstallGenerator.start(args, destination_root: @root, shell: NoPromptShell.new)
    out.string
  ensure
    $stdout = original
  end

  def snapshot
    Dir.glob("**/*", base: @root).sort.to_h { |f| [ f, File.file?(File.join(@root, f)) ? read(f) : :dir ] }
  end

  # --- on a fresh app

  def fresh_app
    write("config/initializers/filter_parameter_logging.rb", FILTER_LOGGING)
  end

  test "on a fresh app mounts the engine, writes the initializer and the yml, and filters code/state" do
    fresh_app
    run_generator

    assert_includes read("config/routes.rb"), 'mount Partitia::Cognito::Engine => "/auth"'
    assert_includes read("config/initializers/partitia_cognito.rb"), "Partitia::Cognito::Config.issuer"
    assert_includes read("config/initializers/filter_parameter_logging.rb"),
                    "filter_parameters += [\n  :code, :state, :nonce,\n  :passw"
  end

  test "on a fresh app writes a yml for development (pcm's Authentik), test and production, with no secret" do
    fresh_app
    run_generator
    yml = YAML.safe_load(read("config/partitia_cognito.yml"))

    assert_equal %w[development production test], yml.keys.sort
    assert_equal(
      {
        "issuer" => "http://localhost:9000/application/o/dummy/",
        "client_id" => "dummy",
        "client_type" => "public",
        "scopes" => %w[openid email profile]
      },
      yml["development"]
    )
    assert_equal({ "issuer" => "http://authentik.test/application/o/dummy/", "client_id" => "test-client-id" },
                 yml["test"].slice("issuer", "client_id"))
    assert_not_includes yml.values.flat_map(&:keys), "client_secret"
  end

  test "on a fresh app takes the Authentik slug from --app-slug" do
    fresh_app
    run_generator([ "--app-slug", "my-app" ])

    development = YAML.safe_load(read("config/partitia_cognito.yml"))["development"]

    assert_equal({ "issuer" => "http://localhost:9000/application/o/my-app/", "client_id" => "my-app" },
                 development.slice("issuer", "client_id"))
  end

  test "on a fresh app prints the entry points under the mount and what is left to do" do
    fresh_app
    output = run_generator([ "--mount-path", "/sso" ])

    [ "GET    /sso/login", "GET    /sso/callback", "DELETE /sso/logout",
      "pcm up authentik", "http://localhost:3000/sso/callback", "PARTITIA_COGNITO_CLIENT_SECRET" ].each do |text|
      assert_includes output, text
    end
  end

  test "on a fresh app changes nothing and asks nothing on a second run" do
    fresh_app
    run_generator
    before = snapshot

    output = run_generator

    assert_equal before, snapshot
    [ "already mounts Partitia::Cognito::Engine", "config/initializers/partitia_cognito.rb exists",
      "config/partitia_cognito.yml exists", "already filters code, state" ].each do |text|
      assert_includes output, text
    end
  end

  # --- on an app with its own files

  test "keeps a host's own initializer and yml" do
    write("config/initializers/filter_parameter_logging.rb", FILTER_LOGGING)
    write("config/initializers/partitia_cognito.rb", "# mine\n")
    write("config/partitia_cognito.yml", "development: {}\n")

    run_generator

    assert_equal "# mine\n", read("config/initializers/partitia_cognito.rb")
    assert_equal "development: {}\n", read("config/partitia_cognito.yml")
  end

  test "adds only the param that is missing" do
    write("config/initializers/filter_parameter_logging.rb", FILTER_LOGGING.sub(":passw,", ":state, :passw,"))

    run_generator

    content = read("config/initializers/filter_parameter_logging.rb")

    assert_equal 1, content.scan(":state").size
    assert_includes content, "  :code, :nonce,\n"
  end

  test "appends a filter line when the host's file has no bracketed list" do
    write("config/initializers/filter_parameter_logging.rb",
          "Rails.application.config.filter_parameters += %i[passw]\n")

    run_generator

    assert read("config/initializers/filter_parameter_logging.rb")
      .end_with?("Rails.application.config.filter_parameters += %i[code state nonce]\n")
  end

  test "creates the filter file when the host has none" do
    run_generator

    assert_includes read("config/initializers/filter_parameter_logging.rb"),
                    "Rails.application.config.filter_parameters += %i[code state nonce]"
  end
end
