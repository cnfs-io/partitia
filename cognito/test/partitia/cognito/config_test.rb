require "test_helper"

class Partitia::CognitoTest < ActiveSupport::TestCase
  test "defaults policy_resolver to :invite_only (fail closed)" do
    assert_equal :invite_only, Partitia::Cognito.policy_resolver.call(nil)
  end

  test "defaults session_key to :partitia_iam_user_id" do
    assert_equal :partitia_iam_user_id, Partitia::Cognito.session_key
  end

  test "defaults the sign-in/out paths to /" do
    assert_equal "/", Partitia::Cognito.after_sign_in_path
    assert_equal "/", Partitia::Cognito.after_sign_out_path
  end

  test "defaults the failure path to the sign-out path" do
    Partitia::Cognito.after_sign_out_path = "/bye"

    assert_equal "/bye", Partitia::Cognito.after_failure_path
    Partitia::Cognito.after_failure_path = "/me"

    assert_equal "/me", Partitia::Cognito.after_failure_path
  end

  test "raises a helpful configuration error when identity_resolver is unset" do
    error = assert_raises(Partitia::Cognito::ConfigurationError) { Partitia::Cognito.identity_resolver }
    assert_match(/identity_resolver is not configured/, error.message)
  end

  test "raises a helpful configuration error when provider is unset" do
    error = assert_raises(Partitia::Cognito::ConfigurationError) { Partitia::Cognito.provider }
    assert_match(/provider is not configured/, error.message)
  end
end
