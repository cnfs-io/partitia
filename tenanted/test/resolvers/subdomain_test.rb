require "test_helper"

class Partitia::Tenanted::Resolvers::SubdomainTest < ActiveSupport::TestCase
  def resolve(host, **opts)
    Partitia::Tenanted::Resolvers::Subdomain.new(**opts).call(FakeRequest.new(host: host))
  end

  test "returns the leftmost label as the tenant name" do
    assert_equal "acme", resolve("acme.example.com")
  end

  test "resolves a *.localhost host (development), which no public suffix lists" do
    assert_equal "acme", resolve("acme.localhost")
    assert_nil resolve("localhost")
  end

  test "excludes www by default" do
    assert_nil resolve("www.example.com")
  end

  test "returns nil when there is no subdomain" do
    assert_nil resolve("example.com")
  end

  test "returns nil for an IPv4 host (never a tenant)" do
    assert_nil resolve("203.0.113.5")
  end

  test "returns nil for an IPv6 host" do
    assert_nil resolve("::1")
  end

  test "takes only the first label of a nested subdomain by default" do
    assert_equal "acme", resolve("acme.staging.example.com")
  end

  test "uses the full subdomain when first_label_only is false" do
    assert_equal "acme.staging", resolve("acme.staging.example.com", first_label_only: false)
  end

  test "honors a custom exclusion list" do
    assert_nil resolve("admin.example.com", excluded: %w[admin])
    assert_equal "acme", resolve("acme.example.com", excluded: %w[admin])
  end
end
