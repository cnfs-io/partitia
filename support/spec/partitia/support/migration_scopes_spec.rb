require "spec_helper"
require "tmpdir"
require "fileutils"
require "pathname"

RSpec.describe "Partitia::Support.register_migration_scopes" do
  let(:rails) { Module.new }
  let(:engine_base) { Class.new }

  around do |example|
    Dir.mktmpdir do |dir|
      @root = Pathname.new(dir)
      example.run
    end
  end

  before do
    Partitia::Support.reset_migration_scopes!
    FileUtils.mkdir_p(@root.join("db/migrate"))
    FileUtils.mkdir_p(@root.join("db/global_migrate"))
    root = @root
    rails.define_singleton_method(:root) { root }
    stub_const("Rails", rails)
    stub_const("Rails::Engine", engine_base)
    allow(Partitia::Support).to receive(:plugins).and_return([])
  end

  after { Partitia::Support.reset_migration_scopes! }

  it "defaults to one :primary scope from db/migrate" do
    expect(Partitia::Support.migrations_paths_for).to eq(primary: "db/migrate")
  end

  it "replaces the default with the first registration, and adds to it after" do
    Partitia::Support.register_migration_scopes(tenant: "db/migrate", global: "db/global_migrate")
    Partitia::Support.register_migration_scopes(analytics: "db/analytics_migrate")

    expect(Partitia::Support.migrations_paths_for)
      .to eq(tenant: "db/migrate", global: "db/global_migrate", analytics: "db/analytics_migrate")
  end

  it "accepts the same scope and folder again, and refuses another folder" do
    Partitia::Support.register_migration_scopes(tenant: "db/migrate")

    expect { Partitia::Support.register_migration_scopes(tenant: "db/migrate") }.not_to raise_error
    expect { Partitia::Support.register_migration_scopes(tenant: "db/tenant_migrate") }
      .to raise_error(ArgumentError, /already "db\/migrate"/)
  end

  it "is not mutable from outside (registration is the API)" do
    expect { Partitia::Support.migrations_paths_for[:x] = "db/x" }.to raise_error(FrozenError)
  end

  it "collects the registered scopes when registered before the paths are collected" do
    Partitia::Support.register_migration_scopes(tenant: "db/migrate", global: "db/global_migrate")
    Partitia::Support.collect_migrations_paths!

    expect(Partitia::Support.migrations_paths).to eq(
      tenant: [ @root.join("db/migrate").to_s ], global: [ @root.join("db/global_migrate").to_s ]
    )
  end

  it "collects again when registered after the paths were collected (load order does not matter)" do
    Partitia::Support.collect_migrations_paths!
    expect(Partitia::Support.migrations_paths.keys).to eq([ :primary ])

    Partitia::Support.register_migration_scopes(tenant: "db/migrate", global: "db/global_migrate")

    expect(Partitia::Support.migrations_paths.keys).to eq(%i[tenant global])
    expect(Partitia::Support.migrations_paths[:global]).to eq([ @root.join("db/global_migrate").to_s ])
  end
end
