require "test_helper"

class Partitia::Cognito::EngineTest < ActiveSupport::TestCase
  test "registers itself with partitia-support (ARCHITECTURE §3)" do
    assert_includes Partitia::Support.plugins, Partitia::Cognito::Engine
    assert_includes Partitia::Support.each_plugin.to_a, Partitia::Cognito::Engine
  end

  test "names the pcm service it needs (ARCHITECTURE §9)" do
    spec = Gem::Specification.load(File.expand_path("../../../partitia-cognito.gemspec", __dir__))

    assert_equal "authentik", spec.metadata["partitia.services"]
  end
end
