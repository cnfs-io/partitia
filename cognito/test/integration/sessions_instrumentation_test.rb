require "test_helper"

# §2: the broker's SessionsController emits partitia_cognito.sessions_controller.<verb>
# notifications; #callback records the exact resolution outcome on its payload so
# a login's success/failure reason is visible in the trace. Asserted at the
# notification layer over the real request flow.
class SessionsInstrumentationTest < ActionDispatch::IntegrationTest
  include BrokerFlow

  def callback_payloads(&block)
    payloads_for("partitia_cognito.sessions_controller.callback", &block)
  end

  test "records outcome=success and the policy on a completed login" do
    Partitia::Cognito.policy_resolver = ->(_request) { :jit }
    Partitia::Cognito.identity_resolver =
      ->(_assertion, _policy, _link) { FakeResult.new(true, FakePrincipal.new(4242), nil) }

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    payloads = callback_payloads do
      get "/auth/callback", params: { code: "auth-code", state: q["state"] }
    end

    assert_equal 1, payloads.size
    assert_equal({ outcome: "success", policy: "jit" }, payloads.first.slice(:outcome, :policy))
  end

  test "records outcome=invalid_state and never exchanges the code on a bad state" do
    Partitia::Cognito.identity_resolver = ->(*) { raise "resolver must not be called" }
    start_login

    payloads = callback_payloads do
      get "/auth/callback", params: { code: "c", state: "wrong-state" }
    end

    assert_equal "invalid_state", payloads.first[:outcome]
  end

  test "records outcome=verification_failed on a tampered token, leaking nothing" do
    Partitia::Cognito.identity_resolver = ->(*) { raise "must not resolve" }

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: "tampered"))

    payloads = callback_payloads do
      get "/auth/callback", params: { code: "c", state: q["state"] }
    end

    assert_equal "verification_failed", payloads.first[:outcome]
  end

  test "records the resolver failure reason as the outcome" do
    Partitia::Cognito.identity_resolver = ->(*) { FakeResult.new(false, nil, "unknown_identity") }

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    payloads = callback_payloads do
      get "/auth/callback", params: { code: "c", state: q["state"] }
    end

    assert_equal "unknown_identity", payloads.first[:outcome]
  end

  # The cardinality/PII guard over the controller spans: a completed login (which
  # resolves a principal and establishes a session) must leave no sensitive field
  # on any partitia-cognito span. Forbidden set read from the redaction config.
  test "attaches no sensitive field to any span across a full login (list from RedactionConfig)" do
    sensitive = Partitia::Support::RedactionConfig.sensitive_fields
    Partitia::Cognito.policy_resolver = ->(_request) { :jit }
    Partitia::Cognito.identity_resolver =
      ->(_assertion, _policy, _link) { FakeResult.new(true, FakePrincipal.new(4242), nil) }

    q = start_login
    stub_token_endpoint(id_token: id_token(nonce: q["nonce"]))

    captured = []
    callback = ->(name, _s, _f, _id, payload) { captured << [ name, payload ] }
    ActiveSupport::Notifications.subscribed(callback, /\Apartitia_cognito\./) do
      get "/auth/callback", params: { code: "auth-code", state: q["state"] }
    end

    assert_not_empty captured
    captured.each do |name, payload|
      leaked = payload.keys.map(&:to_sym) & sensitive

      assert_empty leaked, "#{name} leaked sensitive attribute(s): #{leaked.inspect}"
    end
  end
end
