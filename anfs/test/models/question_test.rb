require "test_helper"

class Partitia::Anfs::QuestionTest < ActiveSupport::TestCase
  Question = Partitia::Anfs::Question

  ROW = { "item" => "anfs-g61vs", "title" => "Partitia's engine", "id" => "Q1", "round" => 1,
          "prompt" => "Same host first?", "type" => "bool", "options" => [], "state" => "open",
          "asked_by" => "agent:claude", "asked_at" => "2026-12-21T08:40:34+08:00" }.freeze

  test "where: dsm.record.question.list's rows, the states joined" do
    fake = stub_anfs([ "dsm.record.question.list", { "space" => "anfs", "state" => "open,discuss" } ] => [ ROW ])
    question = Question.where(space: "anfs", state: %w[open discuss]).sole

    assert_equal "Q1", question.id
    assert_equal "anfs-g61vs", question.item
    assert_predicate question, :open?
    assert_equal Time.utc(2026, 12, 21, 0, 40, 34), question.asked_at
    assert_equal [ "dsm.record.question.list" ], fake.asked.map(&:method)
  end

  test "find: by item and id; NotFound" do
    stub_anfs([ "dsm.record.question.list", { "space" => "anfs", "id" => "anfs-g61vs" } ] => [ ROW ])

    assert_equal "Q1", Question.find("anfs-g61vs", "Q1", space: "anfs").id
    assert_raises(Partitia::Anfs::NotFound) { Question.find("anfs-g61vs", "Q9", space: "anfs") }
  end

  test "ask: dsm.record.ask, the question asked read back" do
    fake = stub_anfs(grant: "write") do |method, _, _|
      case method
      when "dsm.record.ask" then [ { "id" => "anfs-g61vs", "questions" => [ "Q2" ], "round" => 2 } ]
      when "dsm.record.question.list" then [ ROW, ROW.merge("id" => "Q2", "round" => 2, "prompt" => "Which?", "type" => "select") ]
      end
    end
    question = Question.ask(space: "anfs", item: "anfs-g61vs", prompt: "Which?", type: "select", options: %w[a b], by: "human:ops")

    assert_equal "Q2", question.id
    assert_equal({ "space" => "anfs", "id" => "anfs-g61vs", "question" => "Which?", "type" => "select",
                   "options" => "a,b", "by" => "human:ops" }, fake.asked.first.params)
  end

  test "ask under the read grant: Refused" do
    assert_raises(Partitia::Anfs::Refused) { Question.ask(space: "anfs", item: "anfs-g61vs", prompt: "?") }
  end

  test "answer: dsm.record.answer, the value as dsm takes it" do
    fake = stub_anfs(grant: "write") { [ { "state" => "answered" } ] }
    question = Question.new(space: "anfs", item: "anfs-g61vs", id: "Q1", state: "open")

    question.answer(true, note: "yes")

    assert_predicate question, :answered?
    assert_equal({ "space" => "anfs", "id" => "anfs-g61vs", "question" => "Q1", "value" => "true", "note" => "yes" },
                 fake.asked.first.params)
  end

  test "wire values: bool, multi, none, text" do
    assert_equal "false", Question.wire_value(false)
    assert_equal "a,b", Question.wire_value(%w[a b])
    assert_equal "-", Question.wire_value([])
    assert_equal "later", Question.wire_value("later")
  end
end
