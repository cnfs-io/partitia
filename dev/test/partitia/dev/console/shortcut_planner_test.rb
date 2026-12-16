require "test_helper"

class Partitia::Dev::Console::ShortcutPlannerTest < ActiveSupport::TestCase
  Planner = Partitia::Dev::Console::ShortcutPlanner

  test ".candidates for single-capital names: first letter, then extend letter by letter" do
    assert_equal %w[a ag age agen agent], Planner.candidates("Agent")
  end

  test ".candidates for two-capital names: initials, then extend into the last word" do
    assert_equal %w[ap apr apro aprof aprofi aprofil aprofile], Planner.candidates("AgentProfile")
  end

  test ".candidates for three-capital names: initials, then the 3rd capital, then extend the last word off the first two" do
    assert_equal %w[vp vpi vpt vpte vptem], Planner.candidates("ViewPortItem")
  end

  test ".candidates treats digits as part of the word" do
    assert_equal %w[v v2], Planner.candidates("V2")
  end

  test ".extend_word appends progressively longer prefixes of the tail" do
    assert_equal %w[apr apro aprof], Planner.extend_word("ap", "rof")
    assert_equal [], Planner.extend_word("", "")
  end

  test ".assign_code returns the first unclaimed full shortcut" do
    assert_equal "ca", Planner.assign_code("c", "Agent", [])
    assert_equal "cage", Planner.assign_code("c", "Agent", %w[ca cag])
  end

  test ".assign_code returns nil when the whole class name is exhausted" do
    assert_nil Planner.assign_code("c", "Ab", %w[ca cab])
  end

  test ".models_for finds concrete ActiveRecord models directly under the namespace" do
    expected = [
      DevFixtures::Chorus::Agent,
      DevFixtures::Chorus::AgentProfile,
      DevFixtures::Chorus::Artifact,
      DevFixtures::Chorus::Skill,
      DevFixtures::Chorus::Source
    ]

    assert_equal expected.sort_by(&:name), Planner.models_for(DevFixtures::Chorus).sort_by(&:name)
  end

  test ".models_for skips nested models, abstract classes and non-models" do
    found = Planner.models_for(DevFixtures::Chorus)

    assert_not_includes found, DevFixtures::Chorus::Source::Git
    assert_not_includes found, DevFixtures::Chorus::Base
  end

  test ".models_for does not match sibling namespaces sharing a name prefix" do
    assert_not_includes Planner.models_for(DevFixtures::Chorus), DevFixtures::ChorusExtra::Thing
    assert_equal [ DevFixtures::ChorusExtra::Thing ], Planner.models_for(DevFixtures::ChorusExtra)
  end

  test ".models_for returns [] for a namespace with no models" do
    assert_equal [], Planner.models_for(DevFixtures::Empty)
  end

  test ".plan assigns codes alphabetically within a namespace, first claim wins (README example)" do
    plans = Planner.plan([ { module: DevFixtures::Chorus, letter: "c" } ])

    assert_equal %w[ca cap car cs cso], plans.map { |p| p[:prefix] }
    assert_equal(
      {
        DevFixtures::Chorus::Agent => "ca",
        DevFixtures::Chorus::AgentProfile => "cap",
        DevFixtures::Chorus::Artifact => "car",
        DevFixtures::Chorus::Skill => "cs",
        DevFixtures::Chorus::Source => "cso"
      },
      codes(plans)
    )
  end

  test ".plan checks uniqueness across namespaces sharing a letter, in registration order" do
    plans = Planner.plan([
      { module: DevFixtures::Chorus, letter: "c" },
      { module: DevFixtures::Curry, letter: "c" }
    ])

    assert_codes({ DevFixtures::Chorus::Agent => "ca", DevFixtures::Curry::Agent => "cag", DevFixtures::Curry::Cart => "cc" }, plans)
  end

  test ".plan lets the earlier-registered namespace win the shorter code" do
    plans = Planner.plan([
      { module: DevFixtures::Curry, letter: "c" },
      { module: DevFixtures::Chorus, letter: "c" }
    ])

    assert_codes({ DevFixtures::Curry::Agent => "ca", DevFixtures::Chorus::Agent => "cag" }, plans)
  end

  test ".plan does not collide when letters differ" do
    plans = Planner.plan([
      { module: DevFixtures::Chorus, letter: "c" },
      { module: DevFixtures::Curry, letter: "k" }
    ])

    assert_codes({ DevFixtures::Chorus::Agent => "ca", DevFixtures::Curry::Agent => "ka" }, plans)
  end

  test ".plan plans explicit models after namespaces in the same collision set" do
    plans = Planner.plan(
      [ { module: DevFixtures::Chorus, letter: "c" } ],
      models: [ { klass: DevFixtures::Tenant, letter: "t" }, { klass: DevFixtures::Chorus::Agent, letter: "c" } ]
    )

    assert_equal [ { prefix: "tt", klass: DevFixtures::Tenant }, { prefix: "cag", klass: DevFixtures::Chorus::Agent } ], plans.last(2)
  end

  test ".plan accepts symbol letters" do
    plans = Planner.plan([], models: [ { klass: DevFixtures::Tenant, letter: :t } ])

    assert_equal [ { prefix: "tt", klass: DevFixtures::Tenant } ], plans
  end

  test ".plan honors pre-claimed codes without mutating the caller's array" do
    claimed = %w[tt]
    plans = Planner.plan([], models: [ { klass: DevFixtures::Tenant, letter: "t" } ], claimed: claimed)

    assert_equal [ { prefix: "tte", klass: DevFixtures::Tenant } ], plans
    assert_equal %w[tt], claimed
  end

  test ".plan skips a model whose code can't be made unique" do
    claimed = %w[t te ten tena tenan tenant].map { |c| "t#{c}" }
    plans = Planner.plan([], models: [ { klass: DevFixtures::Tenant, letter: "t" } ], claimed: claimed)

    assert_equal [], plans
  end

  test ".plan is deterministic across runs" do
    registry = [ { module: DevFixtures::Chorus, letter: "c" }, { module: DevFixtures::Curry, letter: "c" } ]

    assert_equal Planner.plan(registry), Planner.plan(registry)
  end

  private
    def codes(plans) = plans.to_h { |p| [ p[:klass], p[:prefix] ] }

    def assert_codes(expected, plans)
      assert_equal expected, codes(plans).slice(*expected.keys)
    end
end
