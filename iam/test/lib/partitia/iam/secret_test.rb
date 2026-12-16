require "test_helper"

class Partitia::Iam::SecretTest < ActiveSupport::TestCase
  Secret = Partitia::Iam::Secret

  test ".generate produces a greppable, high-entropy plaintext secret" do
    secret = Secret.generate

    assert secret.start_with?("iam_secret_")
    assert_not_equal secret, Secret.generate
  end

  test ".verify accepts the matching plaintext and rejects a wrong one" do
    secret = Secret.generate
    digest = Secret.digest(secret)

    assert_not_includes digest, secret # plaintext is not stored
    assert_same true, Secret.verify(secret, digest)
    assert_same false, Secret.verify("iam_secret_wrong", digest)
  end

  test ".digest is stable for the same plaintext+key (HMAC, not salted)" do
    assert_equal Secret.digest("x"), Secret.digest("x")
  end

  test ".verify returns false for blank inputs rather than raising" do
    assert_same false, Secret.verify(nil, "d")
    assert_same false, Secret.verify("s", nil)
  end

  test ".digest changes when the server-side hmac key changes" do
    digest = Secret.digest("x")
    Partitia::Iam.config.hmac_key = "a-different-key"

    assert_not_equal digest, Secret.digest("x")
  ensure
    Partitia::Iam.config.hmac_key = nil
  end
end
