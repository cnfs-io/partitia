require "application_system_test_case"

class HomeTest < ApplicationSystemTestCase
  setup { stub_fake_anfs }

  test "an organisation's Home: its root space, the counts, its spaces, the panels' frames" do
    visit "/acme"

    assert_selector "h1", text: "acme"
    assert_selector "[data-status=ok]"
    within("[data-stat=waiting-on-you]") { assert_text "1" }
    within("[data-stat=open-questions]") { assert_text "2" }
    within("[data-panel=spaces]") do
      assert_link "marketing", href: "/acme/marketing"
      assert_link "old", href: "/acme/old"
    end
    assert_selector "turbo-frame#panel-waiting[src='/panels/waiting?at=%2Facme'][loading=lazy]"
    # The skeleton until the frame loads
    assert_selector "turbo-frame#panel-questions [aria-busy=true]"
  end

  test "the rail: Home, the organisation's Work with its counts, Help" do
    visit "/acme"

    within("[data-sidebar=sidebar]", match: :first) do
      assert_link "Home", href: "/acme"
      assert_selector "[data-sidebar=group-label]", text: "acme"
      assert_link "Items", href: "/acme/items"
      assert_link "Waiting on you", href: "/acme/items?needs%5B%5D=person"
      assert_link "Questions", href: "/acme/questions"
      assert_link "Decisions", href: "/acme/documents?kind%5B%5D=adr"
      assert_link "Reports", href: "/acme/reports"
      assert_link "Help", href: "/help"
      assert_selector "[data-count=waiting]", text: "1"
      assert_selector "[data-count=questions]", text: "2"
    end
  end

  test "a panel: the waiting items, linking to their pages out of the frame" do
    visit "/panels/waiting?at=%2Facme"

    assert_selector "turbo-frame#panel-waiting a[href='/acme/items/acme-aaa02'][target=_top]", text: "Fix the invoice total"
  end

  test "a panel with nothing: what is (not) there" do
    visit "/panels/reports?at=%2Facme%2Fmarketing"

    assert_selector "[data-empty]", visible: :all, count: 0
    assert_text "Weekly"
  end

  test "a panel when anfs does not answer says so, in its frame" do
    stub_fake_anfs { |method, *| Fake.unreachable("connection refused") if method == "dsm.question.list" }
    visit "/panels/questions?at=%2Facme"

    assert_selector "turbo-frame#panel-questions [data-failed=questions]", text: "anfs is not answering"
  end

  test "a sub-space's Home, its paths its own" do
    visit "/acme/marketing"

    assert_selector "h1", text: "marketing"
    assert_link "acme", href: "/acme"
    within("[data-sidebar=sidebar]", match: :first) { assert_link "Items", href: "/acme/marketing/items" }
  end

  test "an organisation with no root space: its spaces to choose from" do
    visit "/beta"

    assert_text "beta has no root space"
    assert_link "beta/app", href: "/beta/app"
  end

  test "an organisation or a sub-space wsm does not know: 404 in the shell" do
    visit "/nope"

    assert_selector "[data-error=not_found]"
    assert_equal 404, page.status_code

    visit "/acme/nowhere"

    assert_equal 404, page.status_code
  end

  test "anfs not answering: 503, what to check" do
    stub_fake_anfs { Fake.unreachable("the toolkit API at tcp://127.0.0.1:47100: Connection refused") }
    visit "/acme"

    assert_equal 503, page.status_code
    assert_selector "[data-error=unreachable]", text: "anfs is not answering"
    assert_text "Connection refused"
  end
end
