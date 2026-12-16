require "test_helper"

class Partitia::Tenanted::ResolversTest < ActiveSupport::TestCase
  test "Base normalizes blank values to nil" do
    base = Partitia::Tenanted::Resolvers::Base.new

    assert_nil base.present_or_nil("")
    assert_nil base.present_or_nil(nil)
    assert_equal "acme", base.present_or_nil("acme")
  end

  test "Base raises NotImplementedError for the abstract #call" do
    assert_raises(NotImplementedError) do
      Partitia::Tenanted::Resolvers::Base.new.call(FakeRequest.new(host: "example.com"))
    end
  end

  test ".default is a subdomain resolver excluding www and the reserved platform handle" do
    default = Partitia::Tenanted::Resolvers.default

    assert_kind_of Partitia::Tenanted::Resolvers::Subdomain, default
    assert_nil default.call(FakeRequest.new(host: "www.example.com"))
    assert_nil default.call(FakeRequest.new(host: "#{Partitia::Tenanted::RESERVED_HANDLE}.example.com"))
    assert_equal "acme", default.call(FakeRequest.new(host: "acme.example.com"))
  end
end
