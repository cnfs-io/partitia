require "test_helper"

class Partitia::Signin::EngineTest < ActiveSupport::TestCase
  test "keeps the engine contract (ARCHITECTURE §3)" do
    assert_includes Partitia::Signin::Engine, Partitia::Support::Engine
    assert_includes Partitia::Support.each_engine.to_a, Partitia::Signin::Engine
  end

  test "names no pcm service: an app's services are the app's (cnfs cli D5)" do
    spec = Gem::Specification.load(File.expand_path("../../../partitia-signin.gemspec", __dir__))

    assert_nil spec.metadata["partitia.services"]
  end
end
