require "open3"
require "test_helper"

# Partitia::Cognito::Config carries the provider connection DATA (issuer, client_id,
# client_secret, scopes) — the anyway_config surface, resolved from
# config/partitia_cognito.yml → credentials.partitia_cognito → ENV["PARTITIA_COGNITO_*"].
# (The behavioral slots on the Partitia::Cognito module are covered in config_test.rb.)
class Partitia::Cognito::ConfigTest < ActiveSupport::TestCase
  Config = Partitia::Cognito::Config

  teardown do
    Config.reset_instance!
    ENV.delete("PARTITIA_COGNITO_ISSUER")
    ENV.delete("PARTITIA_COGNITO_CLIENT_ID")
    ENV.delete("PARTITIA_COGNITO_CLIENT_SECRET")
    ENV.delete("PARTITIA_COGNITO_CLIENT_TYPE")
  end

  test "defaults scopes to the OIDC baseline and leaves connection keys unset" do
    Config.reset_instance!

    assert_equal %w[openid email profile], Config.scopes
    assert_nil Config.issuer
    assert_nil Config.client_id
    assert_nil Config.client_secret
  end

  test "defaults the IdP timeouts and cache TTLs" do
    Config.reset_instance!

    assert_equal 3, Config.open_timeout
    assert_equal 5, Config.read_timeout
    assert_equal 3600, Config.discovery_ttl
    assert_equal 3600, Config.jwks_ttl
  end

  test "requires issuer and client_id only in production" do
    assert_kind_of Config, Config.instance # test: unset is fine

    # The production check is evaluated when the class loads, so load it fresh in
    # a process whose environment is production (without Rails: ANYWAY_ENV).
    script = <<~RUBY
      require "partitia/cognito/config"
      begin
        Partitia::Cognito::Config.new
        puts "loaded"
      rescue Anyway::Config::ValidationError => e
        puts e.message
      end
    RUBY
    lib = File.expand_path("../../../lib", __dir__)
    env = { "ANYWAY_ENV" => "production", "PARTITIA_COGNITO_ISSUER" => nil, "PARTITIA_COGNITO_CLIENT_ID" => nil,
            "SECRET_KEY_BASE_DUMMY" => nil }
    out, = Open3.capture2e(env, RbConfig.ruby, "-I", lib, "-e", script)

    assert_match(/missing or empty: issuer, client_id/, out)

    env.merge!("PARTITIA_COGNITO_ISSUER" => "https://idp.example", "PARTITIA_COGNITO_CLIENT_ID" => "app")
    out, = Open3.capture2e(env, RbConfig.ruby, "-I", lib, "-e", script)

    assert_equal "loaded", out.strip

    # assets:precompile in Rails' Dockerfile: production without the real config.
    env.merge!("PARTITIA_COGNITO_ISSUER" => nil, "PARTITIA_COGNITO_CLIENT_ID" => nil, "SECRET_KEY_BASE_DUMMY" => "1")
    out, = Open3.capture2e(env, RbConfig.ruby, "-I", lib, "-e", script)

    assert_equal "loaded", out.strip
  end

  test "resolves the non-secret connection values from ENV" do
    ENV["PARTITIA_COGNITO_ISSUER"] = "https://idp.example.com/application/o/app"
    ENV["PARTITIA_COGNITO_CLIENT_ID"] = "public-client-id"
    Config.reset_instance!

    assert_equal "https://idp.example.com/application/o/app", Config.issuer
    assert_equal "public-client-id", Config.client_id
  end

  test "resolves the client_secret (a secret) from ENV, never a source literal" do
    ENV["PARTITIA_COGNITO_CLIENT_SECRET"] = "secret-from-env"
    Config.reset_instance!

    assert_equal "secret-from-env", Config.client_secret
  end

  test "client_type defaults to public, which sends no secret even when one is configured" do
    ENV["PARTITIA_COGNITO_CLIENT_SECRET"] = "secret-from-env"
    Config.reset_instance!

    assert_equal "public", Config.client_type
    assert_same false, Config.confidential?
    assert_nil Config.token_secret
  end

  test "client_type confidential sends the client_secret" do
    ENV["PARTITIA_COGNITO_CLIENT_TYPE"] = "confidential"
    ENV["PARTITIA_COGNITO_CLIENT_SECRET"] = "secret-from-env"
    Config.reset_instance!

    assert_equal "secret-from-env", Config.token_secret
  end

  test "client_type confidential requires a client_secret" do
    ENV["PARTITIA_COGNITO_CLIENT_TYPE"] = "confidential"
    Config.reset_instance!

    error = assert_raises(Partitia::Cognito::ConfigurationError) { Config.token_secret }
    assert_match(/confidential but no client_secret/, error.message)
  end

  test "client_type rejects an unknown value" do
    ENV["PARTITIA_COGNITO_CLIENT_TYPE"] = "secret"
    Config.reset_instance!

    error = assert_raises(Partitia::Cognito::ConfigurationError) { Config.confidential? }
    assert_match(/must be one of public, confidential/, error.message)
  end
end
