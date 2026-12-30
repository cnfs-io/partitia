require "application_system_test_case"

class ItemsTest < ApplicationSystemTestCase
  setup { stub_fake_anfs }

  test "the list: open items by default (draft, ready), priority first, their states, the count" do
    visit "/acme/items"

    assert_selector "h1", text: "Items"
    assert_selector "[data-count]", text: "3 of 4 items"
    assert_equal %w[acme-aaa01 acme-aaa02 acme-aaa03], all("[data-item]").map { it["data-item"] }
    within("[data-item=acme-aaa02]") do
      assert_selector "[data-status=draft]"
      assert_text "acme-aaa02 rounding"
      assert_text "you"
    end
    # The filters are in a <details>, closed until a phone opens it (lg shows it by CSS)
    within("[data-facet=state]", visible: :all) do
      assert_checked_field "draft", visible: :all
      assert_checked_field "ready", visible: :all
      assert_unchecked_field "done", visible: :all
    end
  end

  test "filters: a facet, the search box, every state when none is ticked" do
    visit "/acme/items?kind%5B%5D=bug&state%5B%5D="

    assert_equal %w[acme-aaa02], all("[data-item]").map { it["data-item"] }

    visit "/acme/items?state%5B%5D=&q=migration"

    assert_equal %w[acme-aaa04], all("[data-item]").map { it["data-item"] }
  end

  test "the filter form submits as a GET to the list (no JavaScript: Apply)" do
    visit "/acme/items"
    within("[data-facet=unit]", visible: :all) { check "billing", visible: :all }
    find("[data-filters-target=apply]", visible: :all).click

    assert_equal %w[acme-aaa02], all("[data-item]").map { it["data-item"] }
    assert_selector "[data-clear]", visible: :all
  end

  test "Waiting on you: ?needs[]=person" do
    visit "/acme/items?needs%5B%5D=person"

    assert_selector "h1", text: "Waiting on you"
    assert_equal %w[acme-aaa02], all("[data-item]").map { it["data-item"] }
  end

  test "sorting by a column, ascending then descending, aria-sort on it" do
    visit "/acme/items"
    click_on "Title"

    assert_equal [ "An idea for onboarding", "Fix the invoice total", "Ship the quote form" ], all("[data-item] a").map(&:text)
    assert_selector "th[aria-sort=ascending]", text: "Title"

    click_on "Title"

    assert_selector "th[aria-sort=descending]", text: "Title"
    assert_equal "Ship the quote form", first("[data-item] a").text
  end

  test "nothing matches: say so, and how to clear" do
    visit "/acme/items?q=zzz"

    assert_text "No items match"
    assert_link "Reset filters", href: "/acme/items"
  end

  test "a space with no docs store: its empty state, what anfs said and its next: hint, never its stderr" do
    %w[items documents questions].each do |page|
      visit "/beta/app/#{page}"

      assert_text "No docs store here"
      assert_selector "[data-anfs-said]", text: "none of its repositories here is a document store"
      assert_selector "[data-anfs-said]", text: "next: wsm repo list beta/app"
      assert_no_text "only in stderr"
    end
  end

  test "an item: its title, state, the body as Markdown (no raw HTML), what waits on the person" do
    visit "/acme/items/acme-aaa02"

    assert_selector "h1", text: "Fix the invoice total"
    assert_text "acme-aaa02 rounding"
    assert_link "billing", href: "/acme/items?unit%5B%5D=billing"
    assert_link "acme-aaa01", href: "/acme/items/acme-aaa01"
    assert_selector "[data-needs-person]", text: "choose the rounding"
    within("[data-body]") do
      assert_selector "strong", text: "off by a cent"
      assert_selector "input[type=checkbox]"
      assert_no_selector "script"
      assert_no_selector "h1"
    end
  end

  test "an item's questions: their answer forms disabled under the read grant, and why" do
    visit "/acme/items/acme-aaa02"

    within("[data-question=Q1]") do
      assert_text "Round half up?"
      assert_selector "fieldset[disabled]"
      assert_selector "[data-read-only]", text: "Answering needs the write grant"
    end
    within("[data-question=Q2]") do
      assert_field "USD", type: "radio", disabled: true
    end
    within("[data-state-controls]") { assert_selector "fieldset[disabled]" }
  end

  test "an item anfs does not have: 404" do
    visit "/acme/items/acme-zzzzz"

    assert_equal 404, page.status_code
    assert_selector "[data-error=not_found]"
  end

  test "a unit's id is not an item: 404" do
    stub_fake_anfs { |method, params, _| { "id" => "sales", "type" => "unit", "title" => "Sales" } if method == "wim.item.show" && params["ref"] == "sales" }
    visit "/acme/items/sales"

    assert_equal 404, page.status_code
  end
end
