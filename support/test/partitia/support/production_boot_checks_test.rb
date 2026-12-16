# frozen_string_literal: true

require "test_helper"

class Partitia::Support::ProductionBootChecksTest < ActiveSupport::TestCase
  setup { @saved = ENV.delete("SECRET_KEY_BASE_DUMMY") }
  teardown { @saved ? ENV["SECRET_KEY_BASE_DUMMY"] = @saved : ENV.delete("SECRET_KEY_BASE_DUMMY") }

  test "is true in production" do
    assert_same true, Partitia::Support.production_boot_checks?("production")
    assert_same true, Partitia::Support.production_boot_checks?(:production)
  end

  test "is false outside production" do
    assert_same false, Partitia::Support.production_boot_checks?("development")
    assert_same false, Partitia::Support.production_boot_checks?("test")
  end

  test "is false while assets precompile (SECRET_KEY_BASE_DUMMY, set by Rails' Dockerfile)" do
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"

    assert_same false, Partitia::Support.production_boot_checks?("production")
  end

  test "is false without Rails and no environment given" do
    assert_same false, Partitia::Support.production_boot_checks?
  end
end
