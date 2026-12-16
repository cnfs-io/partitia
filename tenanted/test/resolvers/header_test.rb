require "test_helper"

class Partitia::Tenanted::Resolvers::HeaderTest < ActiveSupport::TestCase
  def resolve(headers, **opts)
    Partitia::Tenanted::Resolvers::Header.new(**opts).call(FakeRequest.new(host: "example.com", headers: headers))
  end

  test "reads the default X-Tenant-Id header" do
    assert_equal "acme", resolve({ "HTTP_X_TENANT_ID" => "acme" })
  end

  test "reads a custom header" do
    assert_equal "acme", resolve({ "HTTP_X_ACME_ORG" => "acme" }, header: "X-Acme-Org")
  end

  test "returns nil when the header is absent" do
    assert_nil resolve({})
  end

  test "defaults to untrusted" do
    assert_same false, Partitia::Tenanted::Resolvers::Header.new.trusted
  end
end
