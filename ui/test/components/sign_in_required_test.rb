require "test_helper"

# The sign-in card engines' require_principal renders (Partitia::Support::ActsForPrincipal), and
# the shell's user seams defaulting to partitia-support's actor seams
class Partitia::Ui::SignInRequiredTest < ActiveSupport::TestCase
  User = Struct.new(:name, :email)

  teardown do
    Partitia::Ui.reset!
    Partitia::Support.reset_actor!
  end

  def render_view(view)
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("HTTP_HOST" => "example.com")
    Nokogiri::HTML(controller.view_context.render(view))
  end

  test "asks to sign in, linking the app's sign-in without Turbo" do
    page = render_view(Partitia::Ui::Views::SignInRequired.new(sign_in_path: "/auth/login"))
    link = page.at("[data-sign-in-required] a")

    assert_includes page.text, "Sign in to continue"
    assert_equal "/auth/login", link["href"]
    assert_equal "false", link["data-turbo"]
  end

  test "has no link without a sign-in path" do
    assert_nil render_view(Partitia::Ui::Views::SignInRequired.new).at("[data-sign-in-required] a")
  end

  test "current_user, sign_in_path and user_label default to partitia-support's" do
    Partitia::Support.current_actor = ->(_controller) { User.new("Ada", "ada@example.test") }
    Partitia::Support.sign_in_path = ->(_controller_or_view) { "/auth/login" }
    Partitia::Support.actor_label = ->(user) { user.email }
    view = ApplicationController.new.view_context
    user = Partitia::Ui.current_user.call(view)

    assert_equal "Ada", user.name
    assert_equal "/auth/login", Partitia::Ui.sign_in_path.call(view)
    assert_equal "ada@example.test", Partitia::Ui.user_label.call(user)
  end

  test "the shell's own seams still win" do
    Partitia::Support.sign_in_path = ->(_view) { "/auth/login" }
    Partitia::Ui.sign_in_path = ->(_view) { "/shell/login" }

    assert_equal "/shell/login", Partitia::Ui.sign_in_path.call(nil)
  end
end
