require "test_helper"

class Partitia::Iam::AccountTest < ActiveSupport::TestCase
  Account = Partitia::Iam::Account

  test ".instance is idempotent and always the id=1 row" do
    first = Account.instance(name: "Acme")
    second = Account.instance(name: "Ignored")

    assert_equal Account::SINGLETON_ID, first.id
    assert_equal first, second
    assert_equal 1, Account.count
    assert_equal "Acme", first.reload.name # attrs only applied on create
  end

  test "rejects a second row at the model layer (id inclusion)" do
    Account.instance(name: "Acme")
    other = Account.new(id: 2, name: "Other")

    assert_not_predicate other, :valid?
    assert_predicate other.errors[:id], :present?
  end

  test "rejects a second row at the DB layer (CHECK id = 1)" do
    Account.instance(name: "Acme")
    error = assert_raises(ActiveRecord::StatementInvalid) do
      Account.new(id: 2, name: "Other").save!(validate: false)
    end
    assert_match(/constraint/i, error.message)
  end

  test "requires a name" do
    assert_predicate Account.new(id: 1).tap(&:valid?).errors[:name], :present?
  end

  test "#destroy raises ReadOnlyRecord — singletons are never destroyed" do
    account = Account.instance(name: "Acme")
    assert_raises(ActiveRecord::ReadOnlyRecord) { account.destroy }
    assert_equal 1, Account.count
  end

  test "has a working factory" do
    assert_predicate create(:partitia_iam_account), :persisted?
  end
end
