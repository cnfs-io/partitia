require "test_helper"

class Partitia::Iam::RootRecoveryTest < ActiveSupport::TestCase
  test "invalidates the root's links and old token, issuing a fresh usable one" do
    root = Partitia::Iam::HumanPrincipal.create!(name: "root", email: "root@acme.test", root: true)
    root.identity_links.create!(issuer: "https://idp", subject: "sub-1")
    old_token = root.issue_link_token!

    new_token = Partitia::Iam::RootRecovery.reset!

    assert_empty root.reload.identity_links
    assert_nil Partitia::Iam::HumanPrincipal.find_by_link_token(old_token)
    assert_equal root, Partitia::Iam::HumanPrincipal.find_by_link_token(new_token)
  end

  test "raises when there is no root in the current database" do
    assert_raises(ActiveRecord::RecordNotFound) { Partitia::Iam::RootRecovery.reset! }
  end
end
