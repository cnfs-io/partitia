require "test_helper"

# The default shell (ADR 0008 §4), rendered on its own: the registry for its context,
# the seams for the user menu, the flash, the content slot.
class Partitia::Ui::ShellTest < ActiveSupport::TestCase
  User = Struct.new(:name, :email)

  teardown do
    Partitia::Ui.reset!
    Partitia::Support.navigation.remove(:main, :reports)
    Partitia::Support.navigation.remove(:user, :profile)
  end

  def render_shell(shell = Partitia::Ui::Shell.new(brand: "Acme"), path: "/reports", flash: {})
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("PATH_INFO" => path, "HTTP_HOST" => "example.com")
    controller.request.flash.update(flash)
    html = controller.view_context.render(shell) { "<p id='page'>the page</p>".html_safe }
    Nokogiri::HTML(html)
  end

  test "renders the brand, the content slot, and the main items of its context" do
    Partitia::Support.navigation.add(:main, :reports, context: :default, label: "navigation.reports", path: "/reports", icon: "list")

    page = render_shell(Partitia::Ui::Shell.new(brand: "Acme", context: :default))

    assert_includes page.at("[data-shell=brand]").text, "Acme"
    assert_equal "/reports", page.at("[data-shell=brand]")["href"] # the first main item
    assert_equal "the page", page.at("main #page").text
    assert_equal "Reports", page.at("a[data-shell-nav=reports]").text # an i18n key with no translation: humanized
    assert_equal "page", page.at("a[data-shell-nav=reports]")["aria-current"]
    assert page.at("a[data-shell-nav=reports] svg")
    assert_nil page.at("a[data-shell-nav=tenants]") # :platform's
  end

  test "draws the context Partitia::Ui.context gives" do
    Partitia::Ui.context = ->(_view) { :platform }

    page = render_shell

    assert_equal "/console/tenants", page.at("a[data-shell-nav=tenants]")["href"]
  end

  test "shows the signed-in user, the user items and sign out, through the seams" do
    Partitia::Ui.current_user = ->(_view) { User.new("Ada Lovelace", "ada@example.test") }
    Partitia::Ui.sign_out_path = ->(_view) { "/auth/logout" }
    Partitia::Support.navigation.add(:user, :profile, context: :default, label: "navigation.profile", path: "/me")

    page = render_shell(Partitia::Ui::Shell.new(context: :default))

    assert_includes page.at("[data-shell=user]").text, "Ada Lovelace"
    assert_includes page.at("[data-shell=user]").text, "AL"
    assert_equal "/me", page.at("a[data-shell-nav=profile]")["href"]
    form = page.at("form[action='/auth/logout']")

    assert_equal "delete", form.at("input[name=_method]")["value"]
    assert_equal "false", form["data-turbo"]
    assert_nil page.at("[data-shell=sign-in]")
    # On a phone sign out is its icon, named for screen readers
    assert_equal "Sign out", form.at("[data-shell=sign-out]")["aria-label"]
  end

  test "labels a user by email when it has no name, through user_label" do
    Partitia::Ui.current_user = ->(_view) { User.new(nil, "ada@example.test") }

    assert_includes render_shell.at("[data-shell=user]").text, "ada@example.test"

    Partitia::Ui.user_label = ->(user) { user.email.upcase }

    assert_includes render_shell.at("[data-shell=user]").text, "ADA@EXAMPLE.TEST"
  end

  test "offers sign in (without Turbo: it leaves for the IdP) when nobody is signed in" do
    Partitia::Ui.sign_in_path = ->(_view) { "/auth/login" }

    page = render_shell

    assert_equal "/auth/login", page.at("[data-shell=sign-in]")["href"]
    assert_equal "false", page.at("[data-shell=sign-in]")["data-turbo"]
    assert_nil page.at("[data-shell=user]")
  end

  test "shows neither without the seams" do
    page = render_shell

    assert_nil page.at("[data-shell=sign-in]")
    assert_nil page.at("form")
  end

  test "renders the flash, the text carrying id=<key> (cnfs smoke reads #alert)" do
    page = render_shell(flash: { notice: "Saved.", alert: "Sign-in refused." })

    assert_equal "Saved.", page.at("#notice").text
    assert_equal "Sign-in refused.", page.at("#alert").text
    assert_predicate page.at("#alert").ancestors("[role=alert]"), :present?
    assert_equal "the page", page.at("main #page").text # the content slot, after the flash
  end

  test "renders a block that returns the page, as a Phlex layout's yield does, after the flash" do
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("HTTP_HOST" => "example.com")
    controller.request.flash[:notice] = "Saved."
    layout = Class.new(Phlex::HTML) do
      def view_template = render(Partitia::Ui::Shell.new(brand: "Acme")) { "<p id='page'>the page</p>".html_safe }
    end

    page = Nokogiri::HTML(controller.view_context.render(layout.new))

    assert_equal "Saved.", page.at("#notice").text
    assert_equal "the page", page.at("main #page").text
  end

  test "wraps the main nav to a row of its own on a phone, scrolling sideways" do
    nav = render_shell.at("nav[aria-label=Main]")

    assert_empty %w[order-last w-[calc(100%+1.5rem)] overflow-x-auto sm:order-none sm:w-auto] - nav["class"].split
    assert_empty %w[flex-wrap sm:flex-nowrap] - nav.parent["class"].split
  end

  test "rejects a seam that is not callable" do
    assert_raises(ArgumentError, match: /must respond to #call/) { Partitia::Ui.current_user = "nobody" }
  end
end
