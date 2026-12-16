require "test_helper"

# The dummy eager-loads only when CI is set; this checks Zeitwerk in every run.
class Partitia::Tenanted::EagerLoadTest < ActiveSupport::TestCase
  test "eager loads its app/ without a Zeitwerk error" do
    assert_nothing_raised { Rails.application.eager_load! }
  end
end
