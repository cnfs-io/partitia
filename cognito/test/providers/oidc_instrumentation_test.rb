require "test_helper"

# The provider classes live 3 levels deep (Partitia::Cognito::Providers::Oidc), so
# their instrument helper pins the flat "partitia_cognito" component with the
# concrete provider as subject — events are partitia_cognito.oidc.<verb>. Asserted at
# the notification layer (no OTel SDK); partitia-support's telemetry turns these into spans.
class Partitia::Cognito::Providers::OidcInstrumentationTest < ActiveSupport::TestCase
  VerificationError = Partitia::Cognito::Providers::VerificationError

  setup do
    stub_oidc_discovery
    @provider = oidc_provider
  end

  attr_reader :provider

  test "emits partitia_cognito.oidc.verify with issuer and outcome=verified, never the subject" do
    payloads = payloads_for("partitia_cognito.oidc.verify") do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
    end

    assert_equal 1, payloads.size
    assert_equal({ issuer: OidcHelpers::ISSUER, outcome: "verified" }, payloads.first.slice(:issuer, :outcome))
    # The IdP subject (sub) is PII + a cardinality bomb — never a span attribute.
    assert_not payloads.first.key?(:subject)
  end

  test "records a closed-vocabulary outcome on each verify failure path" do
    cases = {
      "nonce_mismatch" => -> { provider.verify(id_token: id_token, nonce: "different-nonce") },
      "unknown_kid"    => -> { provider.verify(id_token: id_token(kid: "no-such-kid"), nonce: OidcHelpers::NONCE) },
      "bad_signature"  => -> { provider.verify(id_token: id_token(key: OpenSSL::PKey::RSA.generate(2048)), nonce: OidcHelpers::NONCE) },
      "expired"        => -> { provider.verify(id_token: id_token(exp: Time.now.to_i - 60), nonce: OidcHelpers::NONCE) }
    }

    cases.each do |expected_outcome, drive|
      payloads = payloads_for("partitia_cognito.oidc.verify") do
        assert_raises(VerificationError) { drive.call }
      end

      assert_equal expected_outcome, payloads.first[:outcome]
    end
  end

  test "emits a nested partitia_cognito.oidc.signing_key event carrying the kid" do
    payloads = payloads_for("partitia_cognito.oidc.signing_key") do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
    end

    assert_kind_of String, payloads.first[:kid]
    assert_not_equal true, payloads.first[:rotated]
  end

  test "marks rotated=true on the signing_key event when the kid triggers a JWKS refetch" do
    empty = { "keys" => [] }
    stub_request(:get, "#{OidcHelpers::ISSUER}/jwks").to_return(
      { status: 200, headers: { "Content-Type" => "application/json" }, body: empty.to_json },
      { status: 200, headers: { "Content-Type" => "application/json" }, body: jwks.to_json }
    )

    payloads = payloads_for("partitia_cognito.oidc.signing_key") do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
    end

    assert_same true, payloads.first[:rotated]
  end

  test "emits partitia_cognito.oidc.http egress events with method, status, and a bounded endpoint (never the url)" do
    payloads = payloads_for("partitia_cognito.oidc.http") do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
    end

    assert_not_empty payloads
    assert_equal [ "GET" ], payloads.map { |p| p[:method] }.uniq
    assert_equal [ 200 ], payloads.map { |p| p[:status] }.uniq
    # The full URL is a cardinality risk — replaced by a bounded endpoint label.
    payloads.each { |p| assert_includes %w[discovery jwks token], p[:endpoint] }
    assert_not_includes payloads.flat_map(&:keys), :url
  end

  test "emits partitia_cognito.oidc.exchange_code with outcome=ok and a token-endpoint http POST" do
    stub_token_endpoint(id_token: id_token)

    http = nil
    exchange = payloads_for("partitia_cognito.oidc.exchange_code") do
      http = payloads_for("partitia_cognito.oidc.http") do
        provider.exchange_code(code: "auth-code", redirect_uri: "https://app.test/cb", code_verifier: "v")
      end
    end

    assert_equal "ok", exchange.first[:outcome]
    post = http.find { |p| p[:method] == "POST" }

    assert_equal({ endpoint: "token", status: 200 }, post.slice(:endpoint, :status))
  end

  # The cardinality/PII guard (WS1.5): no partitia-cognito span may carry a sensitive
  # / high-cardinality attribute. The forbidden set is READ FROM the redaction
  # config (Plan 006), so a new sensitive field is enforced here automatically.
  test "attaches no sensitive field to any partitia_cognito span (list read from RedactionConfig)" do
    sensitive = Partitia::Support::RedactionConfig.sensitive_fields
    stub_token_endpoint(id_token: id_token)

    captured = []
    callback = ->(name, _s, _f, _id, payload) { captured << [ name, payload ] }
    ActiveSupport::Notifications.subscribed(callback, /\Apartitia_cognito\./) do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
      provider.exchange_code(code: "c", redirect_uri: "https://app.test/cb", code_verifier: "v")
    end

    captured.each do |name, payload|
      leaked = payload.keys.map(&:to_sym) & sensitive

      assert_empty leaked, "#{name} leaked sensitive attribute(s): #{leaked.inspect}"
    end
  end
end
