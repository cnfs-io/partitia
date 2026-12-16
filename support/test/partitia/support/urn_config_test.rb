# frozen_string_literal: true

require "test_helper"

class Partitia::Support::UrnConfigTest < ActiveSupport::TestCase
  teardown do
    Partitia::Support::UrnConfig.reset_instance!
    ENV.delete("PARTITIA_URN_PARTITION")
  end

  test "defaults the partition to partitia" do
    Partitia::Support::UrnConfig.reset_instance!

    assert_equal "partitia", Partitia::Support::UrnConfig.partition
  end

  test "takes the app's partition from PARTITIA_URN_PARTITION" do
    ENV["PARTITIA_URN_PARTITION"] = "acme"
    Partitia::Support::UrnConfig.reset_instance!

    assert_equal "acme", Partitia::Support::UrnConfig.partition
  end
end
