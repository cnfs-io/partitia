require "test_helper"

class Partitia::Iam::PrincipalTest < ActiveSupport::TestCase
  test "STI round-trips a subclass through the base class" do
    human = Partitia::Iam::HumanPrincipal.create!(name: "alice")

    assert_kind_of Partitia::Iam::HumanPrincipal, Partitia::Iam::Principal.find(human.id)
  end

  test "STI stores the subclass in the type column" do
    machine = Partitia::Iam::MachinePrincipal.create!(name: "worker")

    assert_equal "Partitia::Iam::MachinePrincipal", machine.type
  end

  test "owns polymorphic credentials and cascades on destroy" do
    principal = create(:partitia_iam_machine_principal)
    credential = create(:partitia_iam_credential, owner: principal)

    assert_includes principal.credentials, credential
    assert_difference -> { Partitia::Iam::Credential.count }, -1 do
      principal.destroy
    end
  end

  test "#to_urn uses the AWS-style resource_type per subclass and the current handle" do
    Partitia::Iam.config.account_handle = "handle01"
    human = Partitia::Iam::HumanPrincipal.create!(name: "alice")
    machine = Partitia::Iam::MachinePrincipal.create!(name: "worker")

    assert_equal "urn:partitia:iam::handle01:user/#{human.id}", human.to_urn
    assert_equal "urn:partitia:iam::handle01:machine/#{machine.id}", machine.to_urn
  ensure
    Partitia::Iam.config.account_handle = nil
  end

  test "is findable by URN, scoped to the resource type" do
    human = Partitia::Iam::HumanPrincipal.create!(name: "alice")

    assert_equal human, Partitia::Iam::HumanPrincipal.find_by_urn(human.to_urn)
    # A machine URN must not resolve through the human scope.
    machine = Partitia::Iam::MachinePrincipal.create!(name: "worker")

    assert_nil Partitia::Iam::HumanPrincipal.find_by_urn(machine.to_urn)
  end

  test "does not resolve a URN from another partition, service or account" do
    human = Partitia::Iam::HumanPrincipal.create!(name: "alice")
    parsed = Partitia::Iam::Urn.parse(human.to_urn)
    build = ->(**over) { Partitia::Iam::Urn.build(**{ account: parsed.account, resource_type: parsed.resource_type, resource_id: parsed.resource_id }.merge(over)) }

    assert_equal human, Partitia::Iam::HumanPrincipal.find_by_urn(build.call)
    assert_nil Partitia::Iam::HumanPrincipal.find_by_urn(build.call(partition: "other"))
    assert_nil Partitia::Iam::HumanPrincipal.find_by_urn(build.call(account: "elsewhere"))
    assert_nil Partitia::Iam::HumanPrincipal.find_by_urn(human.to_urn.sub(":iam:", ":s3:"))
  end

  test "requires a name" do
    assert_predicate Partitia::Iam::HumanPrincipal.new.tap(&:valid?).errors[:name], :present?
  end
end
