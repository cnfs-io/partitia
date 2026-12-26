require "test_helper"

# Plan 005 WS4: diagnostic logging is behavior, so test it with a capturing
# backend (never stdout assertions). Covers tag correctness, level routing,
# redaction, block-form laziness, and the default-level silence contract.
class Partitia::Iam::LoggingTest < ActiveSupport::TestCase
  include LogCapture::Helpers

  def assertion(**overrides)
    { issuer: "https://idp.example", subject: "sub-1", email: "uma@x.test", email_verified: true, name: "Uma" }.merge(overrides)
  end

  test "tags every line from a jit resolve with [partitia_iam]" do
    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)

    assert_not_empty captured_log.messages
    captured_log.messages.each { |message| assert message.start_with?("[partitia_iam]"), message }
  end

  test "tags model lines (credential, human_principal) with [partitia_iam]" do
    credential = create(:partitia_iam_credential)
    credential.owner.issue_link_token! if credential.owner.is_a?(Partitia::Iam::HumanPrincipal)

    assert captured_log.tagged("partitia_iam").any? { |message| message.match?(/credential issued/) }
  end

  test "logs the jit first-sighting provision at info" do
    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)

    assert_includes captured_log.at(:info).join("\n"), "jit provision: created principal"
  end

  test "logs a resolve failure at warn, keyed by the failure vocabulary" do
    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :invite_only) # unknown identity, no token

    assert_includes captured_log.at(:warn).join("\n"), "resolve failed: #{Partitia::Iam::Resolution::UNKNOWN_IDENTITY}"
  end

  test "logs the resolve entry at debug" do
    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)

    assert_includes captured_log.at(:debug).join("\n"), "resolve: policy=jit"
  end

  test "logs a rejected credential auth at warn" do
    credential = create(:partitia_iam_credential)

    Partitia::Iam::Credential.authenticate(credential.access_key_id, "wrong-secret")

    assert_includes captured_log.at(:warn).join("\n"), "credential auth rejected"
  end

  test "never logs a bootstrap/link token across issue, consume, and resolve" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "invitee")
    token = principal.issue_link_token! # sentinel: a real, known token value

    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :invite_only, link_token: token)

    assert_predicate token, :present?
    assert_not_includes captured_log.joined, token
  end

  test "never logs a credential secret across issue and authenticate" do
    credential = create(:partitia_iam_credential)
    secret = credential.secret # sentinel: the one-time plaintext

    Partitia::Iam::Credential.authenticate(credential.access_key_id, secret)

    assert_predicate secret, :present?
    assert_not_includes captured_log.joined, secret
  end

  test "never logs the IdP subject or email on the jit path" do
    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)

    assert_not_includes captured_log.joined, assertion[:subject]
    assert_not_includes captured_log.joined, assertion[:email]
  end

  test "does not evaluate a debug block when the tag level is info" do
    Partitia::Support::Logging.levels["partitia_iam"] = :info
    logger = Partitia::Support::Logging.build_for("Partitia::Iam::Resolution")

    assert_nothing_raised { logger.debug { raise "block must not be evaluated at :info" } }
  end

  test "at :info a jit login emits only the mutation ledger, no debug spam" do
    Partitia::Support::Logging.levels[:default] = :info

    Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)

    assert_empty captured_log.at(:debug)
    assert_empty captured_log.at(:warn)
    # The ledger: jit provision + identity link bound.
    info = captured_log.at(:info)

    assert_equal 2, info.size
    assert_equal 1, info.grep(/jit provision: created principal/).size
    assert_equal 1, info.grep(/identity link bound/).size
  end
end

# The concern's own gem-tag handling (self is the host controller): driven
# through the dummy's ProbeController.
class Partitia::Iam::AuthenticatableLoggingTest < ActionDispatch::IntegrationTest
  include LogCapture::Helpers

  test "tags resolve_current_user under [partitia_iam], not the host controller" do
    get "/whoami"

    assert_includes captured_log.tagged("partitia_iam").join("\n"), "resolve_current_user: authenticated=false"
  end

  test "logs the authz denial at warn under [partitia_iam]" do
    get "/protected"

    assert_includes captured_log.at(:warn).join("\n"), "authz gate: denied (anonymous)"
    assert captured_log.tagged("partitia_iam").any? { |message| message.match?(/authz gate: denied/) }
  end
end
