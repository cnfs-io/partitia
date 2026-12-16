require "test_helper"

class Partitia::Cognito::Providers::RegistryTest < ActiveSupport::TestCase
  test "registers and fetches a provider by name" do
    provider = Object.new
    Partitia::Cognito::Providers::Registry.register(:authentik, provider)

    assert_same provider, Partitia::Cognito::Providers::Registry.fetch(:authentik)
    assert Partitia::Cognito::Providers::Registry.registered?(:authentik)
  end

  test "raises for an unknown provider name" do
    assert_raises(Partitia::Cognito::ConfigurationError) { Partitia::Cognito::Providers::Registry.fetch(:nope) }
  end
end
