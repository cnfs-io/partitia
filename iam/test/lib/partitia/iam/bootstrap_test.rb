require "test_helper"

class Partitia::Iam::BootstrapTest < ActiveSupport::TestCase
  def bootstrap
    Partitia::Iam::Bootstrap.call(name: "Shop", owner_email: "owner@shop.test")
  end

  test "seeds the account and root in a database that has none, with a usable token" do
    result = bootstrap

    assert_not_predicate result, :claimed?
    assert_predicate result.root, :root?
    assert_equal "owner@shop.test", result.root.email
    assert_equal "Shop", Partitia::Iam::Account.instance.name
    assert_equal result.root, Partitia::Iam::HumanPrincipal.find_by_link_token(result.token)
  end

  test "reissues an unclaimed root's token, and the old one stops working" do
    first = bootstrap.token

    second = bootstrap

    assert_equal 1, Partitia::Iam::HumanPrincipal.where(root: true).count
    assert_nil Partitia::Iam::HumanPrincipal.find_by_link_token(first)
    assert_equal second.root, Partitia::Iam::HumanPrincipal.find_by_link_token(second.token)
  end

  test "issues nothing once root has an identity link" do
    root = bootstrap.root
    root.identity_links.create!(issuer: "https://idp", subject: "sub-1")

    result = bootstrap

    assert_predicate result, :claimed?
    assert_equal root, result.root
  end

  test "is the token an :invite_only sign-in redeems, binding the identity to root" do
    token = bootstrap.token
    assertion = Partitia::Iam::Assertion.new(issuer: "https://idp", subject: "akadmin-sub")

    result = Partitia::Iam::Resolution.resolve(assertion: assertion, policy: :invite_only, link_token: token)

    assert_predicate result.principal, :root?
    assert_predicate bootstrap, :claimed?
  end
end
