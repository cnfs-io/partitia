require "test_helper"

class Partitia::Signin::Providers::RegistryTest < ActiveSupport::TestCase
  test "registers and fetches a provider by name" do
    provider = Object.new
    Partitia::Signin::Providers::Registry.register(:authentik, provider)

    assert_same provider, Partitia::Signin::Providers::Registry.fetch(:authentik)
    assert Partitia::Signin::Providers::Registry.registered?(:authentik)
  end

  test "raises for an unknown provider name" do
    assert_raises(Partitia::Signin::ConfigurationError) { Partitia::Signin::Providers::Registry.fetch(:nope) }
  end
end
