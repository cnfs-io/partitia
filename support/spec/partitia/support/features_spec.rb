require "spec_helper"

RSpec.describe "Partitia::Support.feature?" do
  after { Partitia::Support.feature_resolver = nil }

  let(:user) { Struct.new(:flipper_id).new("urn:partitia:iam::acme:principal/1") }

  it "is true for every feature when the app sets no resolver" do
    expect(Partitia::Support.feature?(:anything)).to be(true)
    expect(Partitia::Support.feature?("anything", actor: user)).to be(true)
  end

  it "asks the resolver, with the name as a symbol and the actor" do
    calls = []
    Partitia::Support.feature_resolver = ->(name, actor) { calls << [ name, actor ]; name == :on }

    expect(Partitia::Support.feature?("on", actor: user)).to be(true)
    expect(Partitia::Support.feature?(:off)).to be(false)
    expect(calls).to eq([ [ :on, user ], [ :off, nil ] ])
  end

  it "wraps a URN string so the resolver gets something with #flipper_id" do
    seen = nil
    Partitia::Support.feature_resolver = ->(_name, actor) { seen = actor }

    Partitia::Support.feature?(:on, actor: "urn:partitia:iam::acme:principal/7")

    expect(seen.flipper_id).to eq("urn:partitia:iam::acme:principal/7")
  end

  it "returns a boolean whatever the resolver returns" do
    Partitia::Support.feature_resolver = ->(*) { "yes" }

    expect(Partitia::Support.feature?(:on)).to be(true)
  end

  it "rejects an actor that is neither a flipper actor nor a URN" do
    expect { Partitia::Support.feature?(:on, actor: Object.new) }.to raise_error(ArgumentError, /flipper_id/)
    expect { Partitia::Support.feature?(:on, actor: "bob") }.to raise_error(ArgumentError, /URN/)
  end

  it "rejects a resolver that is not callable" do
    expect { Partitia::Support.feature_resolver = :flipper }.to raise_error(ArgumentError)
  end
end
