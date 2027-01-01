require "application_system_test_case"

class RecordsTest < ApplicationSystemTestCase
  setup { stub_fake_anfs }

  test "questions: the open ones, grouped by item, a link to answer each" do
    visit "/acme/questions"

    assert_selector "h1", text: "Questions"
    within("[data-question-item=acme-aaa02]") do
      assert_text "Round half up?"
      assert_text "Which currency first?"
      assert_text "USD"
      assert_link "Answer", href: "/acme/items/acme-aaa02#q-Q1"
    end
    assert_selector "a[aria-current=page]", text: "Open"
  end

  test "questions in another state: none, said" do
    visit "/acme/questions?state=answered"

    assert_text "No answered questions"
  end

  test "documents: every kind, filtered by kind (Decisions), one with its body" do
    visit "/acme/documents"

    assert_selector "[data-document]", count: 3

    visit "/acme/documents?kind%5B%5D=adr"

    assert_selector "h1", text: "Decisions"
    assert_selector "[data-document]", count: 1
    click_on "Quotes are documents"

    assert_current_path "/acme/documents/adr/0001-quotes.md"
    assert_selector "h1", text: "Quotes are documents"
    within("[data-body]") { assert_text "A document's body." }
  end

  test "reports: the documents of kind report" do
    visit "/acme/reports"

    assert_selector "[data-document]", count: 1
    click_on "Weekly"

    assert_selector "h1", text: "Weekly"
  end

  test "spaces: a space's sub-spaces; every space outside an organisation" do
    visit "/acme/spaces"

    assert_selector "[data-space]", count: 2
    assert_selector "[data-space='acme/old'] [data-status='not installed']"

    visit "/admin/spaces"

    assert_selector "h1", text: "All spaces"
    assert_selector "[data-space]", count: 4
  end

  test "help: the pages and the grant" do
    visit "/help"

    assert_text "Grant: read"
    assert_selector "[data-grant=read]", text: "read only"
  end

  test "a document the store does not have, and one that is no report among the reports: 404" do
    visit "/acme/documents/adr/nope.md"

    assert_equal 404, page.status_code

    visit "/acme/reports/guides/billing.md"

    assert_equal 404, page.status_code
  end
end
