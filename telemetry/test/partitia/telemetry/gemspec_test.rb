require "test_helper"

class Partitia::Telemetry::GemspecTest < ActiveSupport::TestCase
  setup do
    @spec = Gem::Specification.load(File.expand_path("../../../partitia-telemetry.gemspec", __dir__))
  end

  test "names the pcm services it needs" do
    assert_equal "telemetry glitchtip", @spec.metadata["partitia.services"]
  end

  test "depends on partitia-support at runtime" do
    assert_includes @spec.runtime_dependencies.map(&:name), "partitia-support"
  end
end
