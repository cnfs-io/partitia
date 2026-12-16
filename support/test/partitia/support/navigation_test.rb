require "test_helper"

class Partitia::Support::NavigationTest < ActiveSupport::TestCase
  setup do
    @nav = Partitia::Support::Navigation.new
    @view = Struct.new(:admin, :base).new(true, "/console")
  end

  test "returns a section's items for a context, sorted by order then id" do
    @nav.add(:main, :users, label: "x.users", path: "/users", context: :platform, order: 20)
    @nav.add(:main, :tenants, label: "x.tenants", path: "/tenants", context: :platform, order: 10)
    @nav.add(:main, :audit, label: "x.audit", path: "/audit", context: :platform, order: 20)
    @nav.add(:main, :home, label: "x.home", path: "/", context: :tenant)

    assert_equal %i[tenants audit users], ids(:main, context: :platform)
    assert_equal %i[home], ids(:main, context: :tenant)
    assert_equal [], ids(:main)
  end

  test "registers an item in several contexts, and :default when none is named" do
    @nav.add(:user, :sign_out, label: "x.sign_out", path: "/auth/logout", context: %i[tenant platform])
    @nav.add(:main, :about, label: "x.about", path: "/about")

    assert_equal %i[sign_out], ids(:user, context: :tenant)
    assert_equal %i[sign_out], ids(:user, context: "platform")
    assert_equal %i[about], ids(:main, context: :default)
  end

  test "filters by visible_if, called with the view, only when a view is given" do
    @nav.add(:main, :tenants, label: "x", path: "/t", context: :platform, visible_if: ->(v) { v.admin })
    @nav.add(:main, :help, label: "x", path: "/h", context: :platform)

    assert_equal %i[help tenants], ids(:main, context: :platform, view: @view)
    @view.admin = false

    assert_equal %i[help], ids(:main, context: :platform, view: @view)
    assert_equal 2, @nav.items(:main, context: :platform).size
  end

  test "resolves a callable path with the view, and a string as it is" do
    item = @nav.add(:main, :tenants, label: "x", path: ->(v) { "#{v.base}/tenants" })
    plain = @nav.add(:main, :home, label: "x", path: "/")

    assert_equal "/console/tenants", item.path_for(@view)
    assert_equal "/", plain.path_for(@view)
  end

  test "keeps the label as the i18n key and the icon as a name (data only)" do
    item = @nav.add(:main, :tenants, label: :"partitia_ui.navigation.tenants", path: "/t", icon: :building)

    assert_equal "partitia_ui.navigation.tenants", item.label
    assert_equal "building", item.icon
    assert_predicate item, :frozen?
  end

  test "replaces an item registered again under the same id (a code reload)" do
    @nav.add(:main, :tenants, label: "old", path: "/t")
    @nav.add(:main, :tenants, label: "new", path: "/t")

    assert_equal %w[new], @nav.items(:main).map(&:label)
  end

  test "removes an item and clears" do
    @nav.add(:main, :tenants, label: "x", path: "/t")
    @nav.add(:user, :me, label: "x", path: "/me")
    @nav.remove(:main, :tenants)

    assert_empty @nav.items(:main)
    assert_equal %i[main user], @nav.sections.sort
    assert_empty @nav.clear.sections
  end

  test "rejects a path that is neither a String nor callable, and a non-callable visible_if" do
    error = assert_raises(ArgumentError) { @nav.add(:main, :x, label: "x", path: 1) }
    assert_match(/path/, error.message)
    error = assert_raises(ArgumentError) { @nav.add(:main, :x, label: "x", path: "/", visible_if: true) }
    assert_match(/visible_if/, error.message)
  end

  test "is one registry for the process" do
    assert_kind_of Partitia::Support::Navigation, Partitia::Support.navigation
    assert_same Partitia::Support.navigation, Partitia::Support.navigation
  end

  private

  def ids(...) = @nav.items(...).map(&:id)
end
