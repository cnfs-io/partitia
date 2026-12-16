require "test_helper"

# Single-tenant regression for the routing seam (Piece 5.2). The tenanted branch
# (returning the active tenant handle) is proven in Plan 004's integration dummy;
# here we lock down that single-tenant behavior is unchanged from Plan 001.
class Partitia::Iam::CurrentAccountHandleTest < ActiveSupport::TestCase
  test "returns an explicit host pin verbatim" do
    Partitia::Iam.config.account_handle = "pinned01"

    assert_equal "pinned01", Partitia::Iam.current_account_handle
  end

  test "mints a real handle (never a sentinel) and memoises it" do
    handle = Partitia::Iam.current_account_handle

    assert_match Partitia::Iam::Handle::FORMAT, handle
    assert_equal handle, Partitia::Iam.current_account_handle
  end

  test "keeps the minted handle off the config (the config stays unpinned)" do
    Partitia::Iam.current_account_handle

    assert_nil Partitia::Iam.config.account_handle
  end

  test "warns, outside tests, that a minted handle lasts only as long as the process" do
    warnings = []
    Rails.env.stub(:test?, false) do
      Rails.logger.stub(:warn, ->(message) { warnings << message }) do
        Partitia::Iam.current_account_handle
      end
    end

    assert_equal 1, warnings.size
    assert_match(/no account_handle pinned; minted \w+ for this process/, warnings.first)
  end
end
