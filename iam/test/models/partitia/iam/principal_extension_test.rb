require "test_helper"

# Principal is an extension point (support D9): the dummy host adds PrincipalExtension from
# its initializer, and every principal type has it
class Partitia::Iam::PrincipalExtensionTest < ActiveSupport::TestCase
  test "is declared and carries the host's extension, to the subclasses too" do
    assert_same true, Partitia::Iam::Principal.extension_point?
    assert_same true, Partitia::Iam::HumanPrincipal.include?(PrincipalExtension)
    assert_equal "Hello, ci", Partitia::Iam::MachinePrincipal.new(name: "ci").dummy_greeting
    assert_respond_to Partitia::Iam::Principal, :named
  end

  test "resolves at boot" do
    assert_includes Partitia::Support::Extensions.registrations, [ "Partitia::Iam::Principal", "PrincipalExtension" ]
    assert_same true, Partitia::Support::Extensions.verify!
  end
end
