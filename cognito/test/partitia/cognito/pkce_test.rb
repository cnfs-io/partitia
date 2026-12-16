require "test_helper"
require "base64"
require "digest"

class Partitia::Cognito::PkceTest < ActiveSupport::TestCase
  test "produces a URL-safe, unpadded S256 challenge for a verifier" do
    verifier = Partitia::Cognito::Pkce.verifier
    challenge = Partitia::Cognito::Pkce.challenge(verifier)

    %w[= + /].each { |char| assert_not_includes challenge, char }
    assert_equal Base64.urlsafe_encode64(Digest::SHA256.digest(verifier), padding: false), challenge
  end

  test "generates distinct verifiers" do
    assert_not_equal Partitia::Cognito::Pkce.verifier, Partitia::Cognito::Pkce.verifier
  end
end
