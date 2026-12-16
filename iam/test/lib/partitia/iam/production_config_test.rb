require "test_helper"

# Partitia::Iam::Config's production checks (partitia-support's Config mechanism), which
# support's railtie runs after the app's initializers.
class Partitia::Iam::ProductionConfigTest < ActiveSupport::TestCase
  setup { @config = Partitia::Iam.config }

  teardown do
    @config.hmac_key = nil
    @config.account_handle = nil
  end

  def verify(env: "production", tenanted: false, &)
    Partitia::Iam.stub(:tenanted?, tenanted) { Partitia::Iam::Config.verify_production!(env) }
  end

  test "is one of the configs support verifies at boot" do
    assert_includes Partitia::Support::Config.production_verified, Partitia::Iam::Config
  end

  test "does nothing outside production" do
    @config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY

    assert_nil verify(env: "development")
  end

  test "refuses the public development literal as the HMAC key" do
    @config.account_handle = "pinned01"
    @config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY

    error = assert_raises(Partitia::Support::Config::ProductionError) { verify }
    assert_match(/partitia_iam: hmac_key is the public development literal/, error.message)
  end

  test "accepts the key derived from secret_key_base and a real explicit key" do
    @config.account_handle = "pinned01"

    assert_same @config, verify

    @config.hmac_key = "a-real-key"

    assert_same @config, verify
  end

  test "does nothing while assets precompile (SECRET_KEY_BASE_DUMMY)" do
    @config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"

    assert_nil verify
  ensure
    ENV.delete("SECRET_KEY_BASE_DUMMY")
  end

  test "refuses an unpinned account handle in a single-tenant app" do
    error = assert_raises(Partitia::Support::Config::ProductionError) { verify }
    assert_match(/no account_handle pinned/, error.message)
  end

  test "allows an unpinned account handle under partitia-tenanted" do
    assert_same @config, verify(tenanted: true)
  end
end
