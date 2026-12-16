# frozen_string_literal: true

require "test_helper"
require "active_record"
require "active_support/testing/event_reporter_assertions"

# Recorded on ActiveRecord (an in-memory SQLite), without Rails
class Partitia::Support::RecordedTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::EventReporterAssertions

  # Its own connection: other tests may point ActiveRecord::Base elsewhere
  class Record < ActiveRecord::Base
    self.abstract_class = true
    establish_connection(adapter: "sqlite3", database: ":memory:")
  end

  ActiveRecord::Migration.verbose = false
  Record.connection.then do |db|
    db.create_table(:recorded_people) { |t| t.string :name }
    db.create_table :recorded_deals do |t|
      t.string :name
      t.references :creator, polymorphic: true
      t.references :updater, polymorphic: true
      t.timestamps
    end
  end

  module Acme
    module Crm
      class Person < Record
        self.table_name = "recorded_people"
      end

      class Deal < Record
        self.table_name = "recorded_deals"
        include Partitia::Support::Recorded

        def win! = announce(:won, contact_id: 3)
      end
    end
  end

  Deal = Acme::Crm::Deal

  setup do
    @yann = Acme::Crm::Person.create!(name: "Yann")
    @zaki = Acme::Crm::Person.create!(name: "Zaki")
  end

  teardown { Partitia::Support::Current.reset }

  test "names events <engine>.<record>.<verb> from the class" do
    assert_equal "crm.deal.won", Deal.event_name(:won)
    assert_equal "lgat", Partitia::Support::Announced.engine_name("Lgat::Enrollment")
    assert_equal "iam", Partitia::Support::Announced.engine_name("Partitia::Iam::Principal")
    assert_equal "app", Partitia::Support::Announced.engine_name("Enrollment")
  end

  test "stamps the actor as creator, then as updater on each change" do
    deal = Partitia::Support::Current.set(actor: @yann) { Deal.create!(name: "Basic") }

    assert_equal [ @yann, @yann ], [ deal.creator, deal.updater ]

    Partitia::Support::Current.set(actor: @zaki) { deal.update!(name: "Basic, January") }
    deal.reload

    assert_equal [ @yann, @zaki ], [ deal.creator, deal.updater ]
    assert_equal [ "Yann", "Zaki" ], [ deal.creator_label, deal.updater_label ]
  end

  test "leaves them blank without an actor (the console, a job)" do
    deal = Deal.create!(name: "Basic")

    assert_nil deal.creator
    assert_nil deal.updater_label
  end

  test "announces created, updated (attribute names only) and destroyed" do
    deal = assert_event_reported("crm.deal.created") { Deal.create!(name: "Basic") }.then { Deal.last }

    assert_event_reported("crm.deal.updated", payload: { id: deal.id, changed: [ "name" ] }) { deal.update!(name: "Advanced") }
    assert_event_reported("crm.deal.destroyed", payload: { id: deal.id }) { deal.destroy! }
  end

  test "announces no update that changed nothing (a touch, a save of the same values)" do
    deal = Deal.create!(name: "Basic")

    assert_no_event_reported("crm.deal.updated") do
      deal.touch
      deal.update!(name: "Basic")
    end
  end

  test "announce: the engine's own verbs, with the id" do
    deal = Deal.create!(name: "Basic")

    assert_event_reported("crm.deal.won", payload: { id: deal.id, contact_id: 3 }) { deal.win! }
  end
end
