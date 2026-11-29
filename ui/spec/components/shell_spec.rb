require "rails_helper"

# The default shell (ADR 0008 §4), rendered on its own: the registry for its context,
# the seams for the user menu, the flash, the content slot.
RSpec.describe Partitia::Ui::Shell do
  User = Struct.new(:name, :email)

  after do
    Partitia::Ui.reset!
    Partitia::Support.navigation.remove(:main, :reports)
    Partitia::Support.navigation.remove(:user, :profile)
  end

  def render_shell(shell = described_class.new(brand: "Acme"), path: "/reports", flash: {})
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("PATH_INFO" => path, "HTTP_HOST" => "example.com")
    controller.request.flash.update(flash)
    html = controller.view_context.render(shell) { "<p id='page'>the page</p>".html_safe }
    Nokogiri::HTML(html)
  end

  it "renders the brand, the content slot, and the main items of its context" do
    Partitia::Support.navigation.add(:main, :reports, context: :default, label: "navigation.reports", path: "/reports", icon: "list")

    page = render_shell(described_class.new(brand: "Acme", context: :default))

    expect(page.at("[data-shell=brand]").text).to include("Acme")
    expect(page.at("[data-shell=brand]")["href"]).to eq("/reports") # the first main item
    expect(page.at("main #page").text).to eq("the page")
    expect(page.at("a[data-shell-nav=reports]").text).to eq("Reports") # an i18n key with no translation: humanized
    expect(page.at("a[data-shell-nav=reports]")["aria-current"]).to eq("page")
    expect(page.at("a[data-shell-nav=reports] svg")).to be_present
    expect(page.at("a[data-shell-nav=tenants]")).to be_nil # :platform's
  end

  it "draws the context Partitia::Ui.context gives" do
    Partitia::Ui.context = ->(_view) { :platform }

    page = render_shell

    expect(page.at("a[data-shell-nav=tenants]")["href"]).to eq("/console/tenants")
  end

  it "shows the signed-in user, the user items and sign out, through the seams" do
    Partitia::Ui.current_user = ->(_view) { User.new("Ada Lovelace", "ada@example.test") }
    Partitia::Ui.sign_out_path = ->(_view) { "/auth/logout" }
    Partitia::Support.navigation.add(:user, :profile, context: :default, label: "navigation.profile", path: "/me")

    page = render_shell(described_class.new(context: :default))

    expect(page.at("[data-shell=user]").text).to include("Ada Lovelace", "AL")
    expect(page.at("a[data-shell-nav=profile]")["href"]).to eq("/me")
    form = page.at("form[action='/auth/logout']")
    expect(form.at("input[name=_method]")["value"]).to eq("delete")
    expect(form["data-turbo"]).to eq("false")
    expect(page.at("[data-shell=sign-in]")).to be_nil
    # On a phone sign out is its icon, named for screen readers
    expect(form.at("[data-shell=sign-out]")["aria-label"]).to eq("Sign out")
  end

  it "labels a user by email when it has no name, through user_label" do
    Partitia::Ui.current_user = ->(_view) { User.new(nil, "ada@example.test") }
    expect(render_shell.at("[data-shell=user]").text).to include("ada@example.test")

    Partitia::Ui.user_label = ->(user) { user.email.upcase }
    expect(render_shell.at("[data-shell=user]").text).to include("ADA@EXAMPLE.TEST")
  end

  it "offers sign in (without Turbo: it leaves for the IdP) when nobody is signed in" do
    Partitia::Ui.sign_in_path = ->(_view) { "/auth/login" }

    page = render_shell

    expect(page.at("[data-shell=sign-in]")["href"]).to eq("/auth/login")
    expect(page.at("[data-shell=sign-in]")["data-turbo"]).to eq("false")
    expect(page.at("[data-shell=user]")).to be_nil
  end

  it "shows neither without the seams" do
    page = render_shell

    expect(page.at("[data-shell=sign-in]")).to be_nil
    expect(page.at("form")).to be_nil
  end

  it "renders the flash, the text carrying id=<key> (cnfs smoke reads #alert)" do
    page = render_shell(flash: { notice: "Saved.", alert: "Sign-in refused." })

    expect(page.at("#notice").text).to eq("Saved.")
    expect(page.at("#alert").text).to eq("Sign-in refused.")
    expect(page.at("#alert").ancestors("[role=alert]")).to be_present
    expect(page.at("main #page").text).to eq("the page") # the content slot, after the flash
  end

  it "renders a block that returns the page, as a Phlex layout's yield does, after the flash" do
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("HTTP_HOST" => "example.com")
    controller.request.flash[:notice] = "Saved."
    layout = Class.new(Phlex::HTML) do
      def view_template = render(Partitia::Ui::Shell.new(brand: "Acme")) { "<p id='page'>the page</p>".html_safe }
    end

    page = Nokogiri::HTML(controller.view_context.render(layout.new))

    expect(page.at("#notice").text).to eq("Saved.")
    expect(page.at("main #page").text).to eq("the page")
  end

  it "wraps the main nav to a row of its own on a phone, scrolling sideways" do
    nav = render_shell.at("nav[aria-label=Main]")

    expect(nav["class"].split).to include("order-last", "w-[calc(100%+1.5rem)]", "overflow-x-auto", "sm:order-none", "sm:w-auto")
    expect(nav.parent["class"].split).to include("flex-wrap", "sm:flex-nowrap")
  end

  it "rejects a seam that is not callable" do
    expect { Partitia::Ui.current_user = "nobody" }.to raise_error(ArgumentError, /must respond to #call/)
  end
end
