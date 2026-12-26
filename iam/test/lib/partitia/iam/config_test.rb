require "test_helper"

# Partitia::Iam::Config is a Partitia::Support::Config subclass — values resolve from
# config/partitia_iam.yml → credentials.partitia_iam → ENV["PARTITIA_IAM_*"]. These tests assert *our*
# keys and defaults (not anyway_config itself) and prove the secret (hmac_key)
# resolves from ENV rather than a source literal.
class Partitia::Iam::ConfigTest < ActiveSupport::TestCase
  teardown { Partitia::Iam::Config.reset_instance! }

  test "exposes the family defaults when nothing is set" do
    Partitia::Iam::Config.reset_instance!

    assert_equal "", Partitia::Iam::Config.region
    assert_equal :partitia_iam_user_id, Partitia::Iam::Config.session_key
    assert_nil Partitia::Iam::Config.account_handle
  end

  test "derives the HMAC key from secret_key_base with no override" do
    Partitia::Iam::Config.reset_instance!

    expected = Rails.application.key_generator.generate_key("partitia_iam/hmac_key", 32)

    assert_equal expected, Partitia::Iam::Config.hmac_key
    assert_not_equal Partitia::Iam::Config::LEGACY_HMAC_KEY, Partitia::Iam::Config.hmac_key
  end

  test "resolves the HMAC key (a secret) from PARTITIA_IAM_HMAC_KEY, never a literal" do
    ENV["PARTITIA_IAM_HMAC_KEY"] = "prod-key-from-env"
    Partitia::Iam::Config.reset_instance!

    assert_equal "prod-key-from-env", Partitia::Iam::Config.hmac_key
  ensure
    ENV.delete("PARTITIA_IAM_HMAC_KEY")
  end

  test "overrides a non-secret default from ENV (PARTITIA_IAM_REGION)" do
    ENV["PARTITIA_IAM_REGION"] = "ap-southeast-1"
    Partitia::Iam::Config.reset_instance!

    assert_equal "ap-southeast-1", Partitia::Iam::Config.region
  ensure
    ENV.delete("PARTITIA_IAM_REGION")
  end

  test "allow_unverified_email boots in development and test only" do
    config = Partitia::Iam::Config.new(allow_unverified_email: true)

    %w[development test].each { |env| assert_nil config.verify_unverified_email!(env) }
    %w[production staging].each do |env|
      error = assert_raises(Anyway::Config::ValidationError) { config.verify_unverified_email!(env) }

      assert_match(/allow_unverified_email is on in #{env}/, error.message)
      assert_not config.unverified_email_allowed?(env)
    end
    assert_nil Partitia::Iam::Config.new.verify_unverified_email!("production")
  end

  test "allow_unverified_email from ENV is a boolean" do
    ENV["PARTITIA_IAM_ALLOW_UNVERIFIED_EMAIL"] = "false"

    assert_same false, Partitia::Iam::Config.new.allow_unverified_email
  ensure
    ENV.delete("PARTITIA_IAM_ALLOW_UNVERIFIED_EMAIL")
  end

  test "has no partition of its own (the app's is Partitia::Support::UrnConfig)" do
    assert_not_respond_to Partitia::Iam::Config.instance, :partition
  end

  # The gem and its tests read/write through Partitia::Iam.config; keep that API intact.
  test "backs the Partitia::Iam.config read/write API with the singleton" do
    assert_same Partitia::Iam::Config.instance, Partitia::Iam.config

    Partitia::Iam.config.account_handle = "pinned01"

    assert_equal "pinned01", Partitia::Iam.config.account_handle
  end
end
