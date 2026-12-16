require "test_helper"
require "open3"
require "rbconfig"

# partitia:support:telemetry's cases (telemetry/generator_cases.rb) in a child process: loading
# Rails' generators here would define `Rails` and break the suite's Rails-free charter.
class Partitia::Support::TelemetryGeneratorTest < ActiveSupport::TestCase
  CASES = File.expand_path("telemetry/generator_cases.rb", __dir__)

  test "partitia:support:telemetry: every case passes in its own process" do
    root = File.expand_path("../..", __dir__)
    out, status = Open3.capture2e(RbConfig.ruby, "-I#{root}/lib", "-I#{root}/test", CASES, chdir: root)

    assert_predicate status, :success?, out
    assert_match(/\d+ runs, \d+ assertions, 0 failures, 0 errors/, out)
  end
end
