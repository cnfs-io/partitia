require "test_helper"

class Partitia::Iam::CredentialTest < ActiveSupport::TestCase
  Credential = Partitia::Iam::Credential

  setup { @owner = create(:partitia_iam_machine_principal) }

  test "mints a valid, parseable access_key_id and stores only a digest" do
    credential = Credential.create!(owner: @owner)

    assert_same true, Partitia::Iam::AccessKeyId.valid?(credential.access_key_id)
    assert_predicate credential.secret_digest, :present?
    assert_not_equal credential.secret, credential.secret_digest
  end

  test "exposes the plaintext secret exactly once (never re-derivable)" do
    credential = Credential.create!(owner: @owner)

    assert credential.secret.start_with?("iam_secret_")

    # Never persisted; a reloaded record cannot surface it.
    assert_nil credential.reload.secret
    assert_nil Credential.find(credential.id).secret
  end

  test "enforces access_key_id uniqueness" do
    first = Credential.create!(owner: @owner)
    dup = Credential.new(owner: @owner, access_key_id: first.access_key_id, secret_digest: "x")

    assert_not_predicate dup, :valid?
  end

  test ".authenticate returns the owner on the happy path" do
    credential = Credential.create!(owner: @owner)

    assert_equal @owner, Credential.authenticate(credential.access_key_id, credential.secret)
  end

  test ".authenticate returns nil for a wrong secret" do
    credential = Credential.create!(owner: @owner)

    assert_nil Credential.authenticate(credential.access_key_id, "iam_secret_wrong")
  end

  test ".authenticate rejects a tampered / malformed key before touching the DB" do
    credential = Credential.create!(owner: @owner)
    tampered = credential.access_key_id.dup
    tampered[-1] = tampered[-1] == "q" ? "r" : "q"

    Credential.stub(:find_by, ->(*) { flunk "looked up a malformed key" }) do
      assert_nil Credential.authenticate(tampered, credential.secret)
      assert_nil Credential.authenticate("garbage", credential.secret)
    end
  end

  test ".authenticate returns nil for an unknown but well-formed key" do
    unknown = Partitia::Iam::AccessKeyId.generate(account_handle: "handle01")

    assert_nil Credential.authenticate(unknown, "iam_secret_x")
  end

  test "a polymorphic owner works for both principal subclasses" do
    human = create(:partitia_iam_human_principal)
    machine = create(:partitia_iam_machine_principal)

    human_cred = Credential.create!(owner: human)
    machine_cred = Credential.create!(owner: machine)

    assert_equal human, Credential.authenticate(human_cred.access_key_id, human_cred.secret)
    assert_equal machine, Credential.authenticate(machine_cred.access_key_id, machine_cred.secret)
  end

  test "#to_urn uses access_key as resource_type and the access_key_id as resource_id" do
    Partitia::Iam.config.account_handle = "handle01"
    credential = Credential.create!(owner: @owner)

    assert_equal "urn:partitia:iam::handle01:access_key/#{credential.access_key_id}", credential.to_urn
  ensure
    Partitia::Iam.config.account_handle = nil
  end
end
