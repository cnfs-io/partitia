require "test_helper"

# Piece 5, single-tenant-testable surface. Partitia::Iam::TenantSeeder.call runs inside an
# already-selected database (Plan 001's contract) and seeds identity there — it
# needs no tenancy to exercise, so we drive it directly with a context double.
# The full multi-tenant behavior (registration into Partitia::Tenanted.after_provision,
# cross-tenant isolation, current_account_handle returning the tenant handle) is
# proven in Plan 004's integration dummy — see the iam progress log
# (cnfs docs, units/iam.progress.md).
class Partitia::Iam::TenantSeederTest < ActiveSupport::TestCase
  def context(name: "Acme", owner_email: "owner@acme.test")
    Struct.new(:name, :owner_email).new(name, owner_email)
  end

  test "seeds the Account singleton with the context name" do
    Partitia::Iam::TenantSeeder.call(context(name: "Acme"))

    assert_equal "Acme", Partitia::Iam::Account.instance.name
  end

  test "seeds exactly one root principal from the context owner email, unclaimed and with no token" do
    seeded = Partitia::Iam::TenantSeeder.call(context(owner_email: "owner@acme.test"))

    root = Partitia::Iam::HumanPrincipal.find_by(root: true)

    assert_equal root, seeded
    assert_equal "owner@acme.test", root.email
    assert_equal 1, Partitia::Iam::HumanPrincipal.where(root: true).count
    # The first-sign-in token comes from Partitia::Iam::Bootstrap, never kept in memory
    assert_nil root.link_token_digest
    assert_not_respond_to Partitia::Iam::TenantSeeder, :last_bootstrap_token
  end

  test "uses one code path for the platform run (name = Platform)" do
    Partitia::Iam::TenantSeeder.call(context(name: "Platform", owner_email: "ops@platform.test"))

    assert_equal "Platform", Partitia::Iam::Account.instance.name
    assert_equal "ops@platform.test", Partitia::Iam::HumanPrincipal.find_by(root: true).email
  end

  test "propagates a raise (a second seed can't create a second root)" do
    Partitia::Iam::TenantSeeder.call(context)
    assert_raises(ActiveRecord::RecordInvalid) { Partitia::Iam::TenantSeeder.call(context) }
  end

  test "is inert in single-tenant apps (not registered without partitia-tenanted)" do
    assert_nil defined?(Partitia::Tenanted)
  end
end
