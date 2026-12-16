require "test_helper"

class Partitia::Support::FeaturesTest < ActiveSupport::TestCase
  setup { @user = Struct.new(:flipper_id).new("urn:partitia:iam::acme:principal/1") }
  teardown { Partitia::Support.feature_resolver = nil }

  test "is true for every feature when the app sets no resolver" do
    assert_same true, Partitia::Support.feature?(:anything)
    assert_same true, Partitia::Support.feature?("anything", actor: @user)
  end

  test "asks the resolver, with the name as a symbol and the actor" do
    calls = []
    Partitia::Support.feature_resolver = ->(name, actor) { calls << [ name, actor ]; name == :on }

    assert_same true, Partitia::Support.feature?("on", actor: @user)
    assert_same false, Partitia::Support.feature?(:off)
    assert_equal [ [ :on, @user ], [ :off, nil ] ], calls
  end

  test "wraps a URN string so the resolver gets something with #flipper_id" do
    seen = nil
    Partitia::Support.feature_resolver = ->(_name, actor) { seen = actor }

    Partitia::Support.feature?(:on, actor: "urn:partitia:iam::acme:principal/7")

    assert_equal "urn:partitia:iam::acme:principal/7", seen.flipper_id
  end

  test "returns a boolean whatever the resolver returns" do
    Partitia::Support.feature_resolver = ->(*) { "yes" }

    assert_same true, Partitia::Support.feature?(:on)
  end

  test "rejects an actor that is neither a flipper actor nor a URN" do
    error = assert_raises(ArgumentError) { Partitia::Support.feature?(:on, actor: Object.new) }
    assert_match(/flipper_id/, error.message)
    error = assert_raises(ArgumentError) { Partitia::Support.feature?(:on, actor: "bob") }
    assert_match(/URN/, error.message)
  end

  test "rejects a resolver that is not callable" do
    assert_raises(ArgumentError) { Partitia::Support.feature_resolver = :flipper }
  end
end
