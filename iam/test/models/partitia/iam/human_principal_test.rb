require "test_helper"

class Partitia::Iam::HumanPrincipalTest < ActiveSupport::TestCase
  HumanPrincipal = Partitia::Iam::HumanPrincipal

  def create_root(email: "root@acme.test")
    HumanPrincipal.create!(name: "root", email: email, root: true)
  end

  test "root rejects a second root at the model layer" do
    create_root
    second = HumanPrincipal.new(name: "root2", root: true)

    assert_not_predicate second, :valid?
    assert_predicate second.errors[:root], :present?
  end

  test "root rejects a second root at the DB layer (partial unique index)" do
    create_root
    second = HumanPrincipal.new(name: "root2", root: true)
    assert_raises(ActiveRecord::RecordNotUnique) { second.save!(validate: false) }
  end

  test "root cannot be demoted through a normal update" do
    root = create_root

    assert_same false, root.update(root: false)
    assert_predicate root.errors[:root], :present?
  end

  test "root cannot be destroyed" do
    root = create_root
    assert_raises(ActiveRecord::ReadOnlyRecord) { root.destroy }
  end

  test "root holds no access keys" do
    root = create_root
    credential = Partitia::Iam::Credential.new(owner: root)

    assert_not_predicate credential, :valid?
    assert_predicate credential.errors[:owner], :present?
  end

  test "root leaves non-root humans and machines unaffected" do
    create_root

    assert_predicate HumanPrincipal.create!(name: "alice"), :persisted?
    assert_predicate HumanPrincipal.create!(name: "bob"), :persisted?
    machine = Partitia::Iam::MachinePrincipal.create!(name: "worker")

    assert_predicate create(:partitia_iam_credential, owner: machine), :persisted?
  end

  test "root forbids a machine from being root" do
    machine = Partitia::Iam::MachinePrincipal.new(name: "worker", root: true)

    assert_not_predicate machine, :valid?
    assert_predicate machine.errors[:root], :present?
  end

  test "link token issues a one-time token, storing only its digest" do
    principal = HumanPrincipal.create!(name: "alice")
    token = principal.issue_link_token!

    assert_predicate token, :present?
    assert_equal Partitia::Iam::Secret.digest(token), principal.link_token_digest
    assert_not_equal token, principal.link_token_digest
    assert_operator principal.link_token_expires_at, :>, Time.current
  end

  test "link token finds a principal by a matching, unexpired token" do
    principal = HumanPrincipal.create!(name: "alice")
    token = principal.issue_link_token!

    assert_equal principal, HumanPrincipal.find_by_link_token(token)
  end

  test "link token returns nil for a wrong token" do
    HumanPrincipal.create!(name: "alice").issue_link_token!

    assert_nil HumanPrincipal.find_by_link_token("iam_secret_bogus")
    assert_nil HumanPrincipal.find_by_link_token(nil)
  end

  test "link token returns nil for an expired token" do
    principal = HumanPrincipal.create!(name: "alice")
    token = principal.issue_link_token!
    principal.update_column(:link_token_expires_at, 1.hour.ago)

    assert_nil HumanPrincipal.find_by_link_token(token)
  end

  test "link token makes a consumed token unusable" do
    principal = HumanPrincipal.create!(name: "alice")
    token = principal.issue_link_token!
    principal.consume_link_token!

    assert_nil principal.link_token_digest
    assert_nil HumanPrincipal.find_by_link_token(token)
  end
end
