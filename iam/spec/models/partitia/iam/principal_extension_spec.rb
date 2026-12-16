require "rails_helper"

# Principal is an extension point (support D9): the dummy host adds PrincipalExtension from
# its initializer, and every principal type has it
RSpec.describe "Partitia::Iam::Principal extension point" do
  it "is declared and carries the host's extension, to the subclasses too" do
    expect(Partitia::Iam::Principal.extension_point?).to be(true)
    expect(Partitia::Iam::HumanPrincipal.include?(PrincipalExtension)).to be(true)
    expect(Partitia::Iam::MachinePrincipal.new(name: "ci").dummy_greeting).to eq("Hello, ci")
    expect(Partitia::Iam::Principal).to respond_to(:named)
  end

  it "resolves at boot" do
    expect(Partitia::Support::Extensions.registrations).to include([ "Partitia::Iam::Principal", "PrincipalExtension" ])
    expect(Partitia::Support::Extensions.verify!).to be(true)
  end
end
