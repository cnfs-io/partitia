require "test_helper"

# Partitia::Iam.verify_production_config!, run from the engine's after_initialize.
class Partitia::Iam::ProductionConfigTest < ActiveSupport::TestCase
  setup { @config = Partitia::Iam.config }
  teardown { @config.hmac_key = nil }

  def verify(env: "production", tenanted: false)
    Partitia::Iam.verify_production_config!(env:, tenanted:)
  end

  test "does nothing outside production" do
    @config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY

    assert_nothing_raised { verify(env: "development") }
  end

  test "refuses the public development literal as the HMAC key" do
    @config.account_handle = "pinned01"
    @config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY

    error = assert_raises(Partitia::Iam::ConfigurationError) { verify }
    assert_match(/hmac_key is the public development literal/, error.message)
  end

  test "accepts the key derived from secret_key_base and a real explicit key" do
    @config.account_handle = "pinned01"
    assert_nothing_raised { verify }

    @config.hmac_key = "a-real-key"
    assert_nothing_raised { verify }
  end

  test "does nothing while assets precompile (SECRET_KEY_BASE_DUMMY)" do
    @config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"

    assert_nothing_raised { verify }
  ensure
    ENV.delete("SECRET_KEY_BASE_DUMMY")
  end

  test "refuses an unpinned account handle in a single-tenant app" do
    error = assert_raises(Partitia::Iam::ConfigurationError) { verify }
    assert_match(/no account_handle pinned/, error.message)
  end

  test "allows an unpinned account handle under partitia-tenanted" do
    assert_nothing_raised { verify(tenanted: true) }
  end
end
