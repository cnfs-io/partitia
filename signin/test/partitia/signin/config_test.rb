require "test_helper"

class Partitia::SigninTest < ActiveSupport::TestCase
  test "defaults policy_resolver to :invite_only (fail closed)" do
    assert_equal :invite_only, Partitia::Signin.policy_resolver.call(nil)
  end

  test "defaults session_key to :partitia_iam_user_id" do
    assert_equal :partitia_iam_user_id, Partitia::Signin.session_key
  end

  test "defaults the sign-in/out paths to /" do
    assert_equal "/", Partitia::Signin.after_sign_in_path
    assert_equal "/", Partitia::Signin.after_sign_out_path
  end

  test "defaults the failure path to the sign-out path" do
    Partitia::Signin.after_sign_out_path = "/bye"

    assert_equal "/bye", Partitia::Signin.after_failure_path
    Partitia::Signin.after_failure_path = "/me"

    assert_equal "/me", Partitia::Signin.after_failure_path
  end

  test "raises a helpful configuration error when identity_resolver is unset" do
    error = assert_raises(Partitia::Signin::ConfigurationError) { Partitia::Signin.identity_resolver }
    assert_match(/identity_resolver is not configured/, error.message)
  end

  test "raises a helpful configuration error when provider is unset" do
    error = assert_raises(Partitia::Signin::ConfigurationError) { Partitia::Signin.provider }
    assert_match(/provider is not configured/, error.message)
  end
end
