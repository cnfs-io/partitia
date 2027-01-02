require "application_system_test_case"

# Writes reach anfs only under the write grant; these run against the fake only (the live smoke
# test reads)
class WritesTest < ApplicationSystemTestCase
  test "answering under the read grant: refused before any request, said in the flash" do
    fake = stub_fake_anfs
    page.driver.submit :post, "/acme/items/acme-aaa02/questions/Q1/answer", { value: "true" }

    assert_selector "#alert", text: "needs the write grant"
    assert_not_includes fake.asked.map(&:method), "dsm.record.answer"
  end

  test "answering under the write grant: dsm answer with the value and the note" do
    answered = nil
    stub_fake_anfs(grant: "write") { |method, params, _| answered = params if method == "dsm.record.answer"; ({}) if method == "dsm.record.answer" }
    visit "/acme/items/acme-aaa02"
    within("[data-question=Q1]") do
      choose "Yes"
      fill_in "note", with: "half up"
      click_on "Answer"
    end

    assert_equal({ "space" => "acme", "id" => "acme-aaa02", "question" => "Q1", "value" => "true", "note" => "half up" }, answered.slice("space", "id", "question", "value", "note"))
    assert_selector "#notice", text: "acme-aaa02 Q1 answered"
  end

  test "setting an item's state under the write grant: dsm item update state=" do
    changed = nil
    stub_fake_anfs(grant: "write") { |method, params, _| (changed = params) && {} if method == "dsm.item.update" }
    visit "/acme/items/acme-aaa01"
    within("[data-state-controls]") { click_on "Done" }

    assert_equal({ "space" => "acme", "id" => "acme-aaa01", "assignment" => [ "state=done" ] }, changed.slice("space", "id", "assignment"))
    assert_selector "#notice", text: "acme-aaa01 is done"
  end

  test "a state dsm refuses: its reason in the flash, on the item's page" do
    stub_fake_anfs(grant: "write") { |method, *| Fake.failed("dsm: acme-aaa01 has open tasks", exit: 1) if method == "dsm.item.update" }
    visit "/acme/items/acme-aaa01"
    within("[data-state-controls]") { click_on "Done" }

    assert_current_path "/acme/items/acme-aaa01"
    assert_selector "#alert", text: "acme-aaa01 has open tasks"
  end

  test "setting a state under the read grant: refused before any request" do
    fake = stub_fake_anfs
    page.driver.submit :post, "/acme/items/acme-aaa01/state", { state: "done" }

    assert_selector "#alert", text: "needs the write grant"
    assert_not_includes fake.asked.map(&:method), "dsm.item.update"
  end
end
