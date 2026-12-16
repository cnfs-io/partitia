require "test_helper"

class Partitia::Cognito::EngineTest < ActiveSupport::TestCase
  test "keeps the engine contract (ARCHITECTURE §3)" do
    assert_includes Partitia::Cognito::Engine, Partitia::Support::Engine
    assert_includes Partitia::Support.each_engine.to_a, Partitia::Cognito::Engine
  end

  test "names the pcm service it needs (ARCHITECTURE §9)" do
    spec = Gem::Specification.load(File.expand_path("../../../partitia-cognito.gemspec", __dir__))

    assert_equal "authentik", spec.metadata["partitia.services"]
  end
end
