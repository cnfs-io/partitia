require "test_helper"

# §3: iam emits standardized notifications for its identity/auth hot paths.
# Asserted at the notification layer (no OTel SDK) — exactly what partitia-support's telemetry
# turns into spans. Also proves the §0 auto-wire: Partitia::Iam models get `instrument`
# with no explicit include on Partitia::Iam::ApplicationRecord.
class Partitia::Iam::InstrumentationTest < ActiveSupport::TestCase
  include NotificationPayloads

  def assertion(**overrides)
    { issuer: "https://idp.example", subject: "sub-1", email: "uma@x.test", email_verified: true, name: "Uma" }.merge(overrides)
  end

  test "Resolution.resolve records policy and outcome=success, nesting a provision_jit span on first sighting" do
    resolve = payloads_for("partitia_iam.resolution.resolve") do
      provision = payloads_for("partitia_iam.resolution.provision_jit") do
        Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)
      end

      assert_equal 1, provision.size
    end

    assert_equal 1, resolve.size
    assert_includes_pairs({ policy: "jit", outcome: "success" }, resolve.first)
  end

  test "Resolution.resolve records the failure vocabulary as the outcome" do
    resolve = payloads_for("partitia_iam.resolution.resolve") do
      Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :invite_only)
    end

    assert_includes_pairs({ outcome: Partitia::Iam::Resolution::UNKNOWN_IDENTITY }, resolve.first)
  end

  test "Credential.authenticate records outcome=authenticated and emits an issue span on create" do
    credential = nil
    issued = payloads_for("partitia_iam.credential.issue") do
      credential = create(:partitia_iam_credential)
    end

    assert_equal 1, issued.size
    # Bounded owner_type dimension — split issuance by principal kind (WS1.2).
    assert_includes %w[HumanPrincipal MachinePrincipal], issued.first[:owner_type]

    secret = credential.secret
    auth = payloads_for("partitia_iam.credential.authenticate") do
      Partitia::Iam::Credential.authenticate(credential.access_key_id, secret)
    end

    assert_includes_pairs({ outcome: "authenticated" }, auth.first)
  end

  test "Credential.authenticate records outcome=malformed for a bad key id (no DB/HMAC work)" do
    auth = payloads_for("partitia_iam.credential.authenticate") do
      Partitia::Iam::Credential.authenticate("not-a-key", "x")
    end

    assert_includes_pairs({ outcome: "malformed" }, auth.first)
  end

  test "HumanPrincipal tokens emit issue_link_token and consume_link_token spans" do
    principal = create(:partitia_iam_human_principal)

    issued = payloads_for("partitia_iam.human_principal.issue_link_token") do
      principal.issue_link_token!
    end

    assert_includes_pairs({ root: false }, issued.first)

    consumed = payloads_for("partitia_iam.human_principal.consume_link_token") do
      principal.consume_link_token!
    end

    assert_equal 1, consumed.size
  end

  test "RootRecovery.reset! emits partitia_iam.root_recovery.reset" do
    create(:partitia_iam_human_principal, root: true)

    events = payloads_for("partitia_iam.root_recovery.reset") { Partitia::Iam::RootRecovery.reset! }

    assert_equal 1, events.size
  end

  # The cardinality/PII guard (WS1.5): no iam span may carry a sensitive/
  # high-cardinality attribute. The forbidden set is READ FROM the redaction
  # config (Plan 006), not hard-coded here — a new sensitive field added to the
  # config is enforced across every span automatically.
  test "cardinality/PII guard: attaches no sensitive field to any iam span (list read from RedactionConfig)" do
    sensitive = Partitia::Support::RedactionConfig.sensitive_fields

    principal = create(:partitia_iam_human_principal)
    credential = create(:partitia_iam_credential)

    payloads = []
    callback = ->(name, _start, _finish, _id, payload) { payloads << [ name, payload ] }
    ActiveSupport::Notifications.subscribed(callback, /\Apartitia_iam\./) do
      Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :jit)
      Partitia::Iam::Credential.authenticate(credential.access_key_id, credential.secret)
      principal.issue_link_token!
    end

    payloads.each do |name, payload|
      leaked = payload.keys.map(&:to_sym) & sensitive

      assert_empty leaked, "#{name} leaked sensitive attribute(s): #{leaked.inspect}"
    end
  end
end
