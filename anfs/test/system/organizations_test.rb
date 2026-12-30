require "application_system_test_case"

class OrganizationsTest < ApplicationSystemTestCase
  setup { stub_fake_anfs }

  test "/ with no organisation remembered: the picker, every organisation wsm knows" do
    visit "/"

    assert_current_path "/organizations"
    assert_selector "h1", text: "Choose an organisation"
    assert_selector "[data-organization]", count: 2
    within("[data-organization=acme]") do
      assert_text "acme"
      assert_text "/spaces/acme"
      assert_text "marketing"
      assert_text "3 spaces · 2 installed"
    end
    within("[data-organization=beta]") { assert_text "no root space" }
  end

  test "an organisation's page is remembered: / goes back to it" do
    visit "/acme"
    visit "/"

    assert_current_path "/acme"
  end

  test "the top bar's picker lists the organisations; the rail offers them outside one" do
    visit "/organizations"

    assert_selector "[data-org-picker=none]", text: "Choose an organisation"
    assert_selector "[data-org=acme]", visible: :all
    assert_selector "[data-org=beta]", visible: :all
    assert_selector "[data-sidebar=sidebar] a[href='/acme']", visible: :all
  end

  test "New organisation: the form is disabled under the read grant, and says so" do
    visit "/new"

    assert_selector "h1", text: "New organisation"
    assert_selector "fieldset[disabled]"
    assert_selector "[data-read-only]", text: "Making an organisation needs the write grant"
  end

  test "New organisation under the write grant: wsm new, then its Home" do
    made = nil
    stub_fake_anfs(grant: "write") do |method, params, _|
      if method == "wsm.space.create"
        made = params
        { "space" => params["space"] }
      elsif method == "wsm.space.show" && params["space"] == "gamma"
        { "space" => "gamma", "status" => "ok" }
      end
    end
    visit "/new"
    fill_in "name", with: "gamma"
    click_on "Make it"

    assert_equal "gamma", made["space"]
    assert made["yes"]
  end

  test "a bad name is said beside the field" do
    stub_fake_anfs(grant: "write")
    visit "/new"
    fill_in "name", with: "Not OK"
    click_on "Make it"

    assert_text "A name is lowercase letters"
  end
end
