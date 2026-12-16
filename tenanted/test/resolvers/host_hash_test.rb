require "test_helper"

class Partitia::Tenanted::Resolvers::HostHashTest < ActiveSupport::TestCase
  def resolve(host, map)
    Partitia::Tenanted::Resolvers::HostHash.new(map).call(FakeRequest.new(host: host))
  end

  test "maps a known host to its tenant" do
    assert_equal "acme", resolve("acme.com", "acme.com" => "acme")
  end

  test "returns nil (not an error) for an unmapped host" do
    assert_nil resolve("unknown.com", "acme.com" => "acme")
  end

  test "matches case-insensitively" do
    assert_equal "acme", resolve("ACME.com", "acme.com" => "acme")
  end

  test "ignores a leading www." do
    assert_equal "acme", resolve("www.acme.com", "acme.com" => "acme")
  end
end
