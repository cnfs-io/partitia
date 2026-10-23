require "spec_helper"

RSpec.describe Partitia::Support::Navigation do
  subject(:nav) { described_class.new }

  let(:view) { Struct.new(:admin, :base).new(true, "/console") }

  it "returns a section's items for a context, sorted by order then id" do
    nav.add(:main, :users, label: "x.users", path: "/users", context: :platform, order: 20)
    nav.add(:main, :tenants, label: "x.tenants", path: "/tenants", context: :platform, order: 10)
    nav.add(:main, :audit, label: "x.audit", path: "/audit", context: :platform, order: 20)
    nav.add(:main, :home, label: "x.home", path: "/", context: :tenant)

    expect(nav.items(:main, context: :platform).map(&:id)).to eq(%i[tenants audit users])
    expect(nav.items(:main, context: :tenant).map(&:id)).to eq(%i[home])
    expect(nav.items(:main).map(&:id)).to eq([])
  end

  it "registers an item in several contexts, and :default when none is named" do
    nav.add(:user, :sign_out, label: "x.sign_out", path: "/auth/logout", context: %i[tenant platform])
    nav.add(:main, :about, label: "x.about", path: "/about")

    expect(nav.items(:user, context: :tenant).map(&:id)).to eq(%i[sign_out])
    expect(nav.items(:user, context: "platform").map(&:id)).to eq(%i[sign_out])
    expect(nav.items(:main, context: :default).map(&:id)).to eq(%i[about])
  end

  it "filters by visible_if, called with the view, only when a view is given" do
    nav.add(:main, :tenants, label: "x", path: "/t", context: :platform, visible_if: ->(v) { v.admin })
    nav.add(:main, :help, label: "x", path: "/h", context: :platform)

    expect(nav.items(:main, context: :platform, view: view).map(&:id)).to eq(%i[help tenants])
    view.admin = false
    expect(nav.items(:main, context: :platform, view: view).map(&:id)).to eq(%i[help])
    expect(nav.items(:main, context: :platform).size).to eq(2)
  end

  it "resolves a callable path with the view, and a string as it is" do
    item = nav.add(:main, :tenants, label: "x", path: ->(v) { "#{v.base}/tenants" })
    plain = nav.add(:main, :home, label: "x", path: "/")

    expect(item.path_for(view)).to eq("/console/tenants")
    expect(plain.path_for(view)).to eq("/")
  end

  it "keeps the label as the i18n key and the icon as a name (data only)" do
    item = nav.add(:main, :tenants, label: :"partitia_ui.navigation.tenants", path: "/t", icon: :building)

    expect(item.label).to eq("partitia_ui.navigation.tenants")
    expect(item.icon).to eq("building")
    expect(item).to be_frozen
  end

  it "replaces an item registered again under the same id (a code reload)" do
    nav.add(:main, :tenants, label: "old", path: "/t")
    nav.add(:main, :tenants, label: "new", path: "/t")

    expect(nav.items(:main).map(&:label)).to eq(%w[new])
  end

  it "removes an item and clears" do
    nav.add(:main, :tenants, label: "x", path: "/t")
    nav.add(:user, :me, label: "x", path: "/me")
    nav.remove(:main, :tenants)

    expect(nav.items(:main)).to be_empty
    expect(nav.sections).to contain_exactly(:main, :user)
    expect(nav.clear.sections).to be_empty
  end

  it "rejects a path that is neither a String nor callable, and a non-callable visible_if" do
    expect { nav.add(:main, :x, label: "x", path: 1) }.to raise_error(ArgumentError, /path/)
    expect { nav.add(:main, :x, label: "x", path: "/", visible_if: true) }.to raise_error(ArgumentError, /visible_if/)
  end

  it "is one registry for the process" do
    expect(Partitia::Support.navigation).to be_a(described_class)
    expect(Partitia::Support.navigation).to be(Partitia::Support.navigation)
  end
end
