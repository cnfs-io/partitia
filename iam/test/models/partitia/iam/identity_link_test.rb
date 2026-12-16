require "test_helper"

class Partitia::Iam::IdentityLinkTest < ActiveSupport::TestCase
  setup { @principal = Partitia::Iam::HumanPrincipal.create!(name: "alice") }

  test "enforces uniqueness of (issuer, subject)" do
    @principal.identity_links.create!(issuer: "https://idp.example", subject: "sub-1")
    dup = Partitia::Iam::IdentityLink.new(issuer: "https://idp.example", subject: "sub-1", principal: @principal)

    assert_not_predicate dup, :valid?
    assert_predicate dup.errors[:subject], :present?
  end

  test "allows one principal to hold links from multiple issuers" do
    @principal.identity_links.create!(issuer: "https://google", subject: "g-1")
    @principal.identity_links.create!(issuer: "https://apple", subject: "a-1")

    assert_equal 2, @principal.identity_links.count
  end

  test "allows the same subject under different issuers" do
    @principal.identity_links.create!(issuer: "https://google", subject: "shared")
    other = Partitia::Iam::IdentityLink.new(issuer: "https://apple", subject: "shared", principal: @principal)

    assert_predicate other, :valid?
  end

  test "rejects a machine principal owner" do
    machine = Partitia::Iam::MachinePrincipal.create!(name: "worker")
    link = Partitia::Iam::IdentityLink.new(issuer: "https://idp", subject: "s", principal: machine)

    assert_not_predicate link, :valid?
    assert_predicate link.errors[:principal], :present?
  end
end
