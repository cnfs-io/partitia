require "test_helper"
require "partitia/dev/db"
require "sqlite3"

class Partitia::Dev::DbTest < ActiveSupport::TestCase
  Db = Partitia::Dev::Db

  setup do
    @dir = Dir.mktmpdir("partitia-dev-db")
    @migrations = File.join(@dir, "migrate")
    FileUtils.mkdir_p(@migrations)
    File.write(File.join(@migrations, "20260101000000_create_widgets.rb"), <<~RUBY)
      class CreateWidgets < ActiveRecord::Migration[8.1]
        def change
          create_table(:widgets) { |t| t.string :name }
        end
      end
    RUBY
    @dev_db = File.join(@dir, "development.sqlite3")
    @config = ActiveRecord::DatabaseConfigurations::HashConfig.new(
      "development", "primary", { adapter: "sqlite3", database: @dev_db, migrations_paths: @migrations }
    )
  end

  teardown { FileUtils.remove_entry(@dir) }

  test ".rebuild_schema! dumps the schema the migrations make, and never opens the development database" do
    schema = File.read(Db.rebuild_schema!(@config, schema_path: File.join(@dir, "db/schema.rb")))

    assert_includes schema, 'create_table "widgets"'
    assert_includes schema, "version: 2026_01_01_000000"
    assert_not File.exist?(@dev_db)
  end

  test ".reset! makes a new file: the schema, the migrations it lacks, then the seed" do
    schema = Db.rebuild_schema!(@config, schema_path: File.join(@dir, "db/schema.rb"))
    File.write(File.join(@migrations, "20260102000000_create_gadgets.rb"), <<~RUBY)
      class CreateGadgets < ActiveRecord::Migration[8.1]
        def change
          create_table(:gadgets)
        end
      end
    RUBY
    query(@dev_db, "create table stale (x int)")
    seeded = false
    path = Db.reset!(@config, root: @dir, schema_path: schema, seed: -> { seeded = true })
    tables = query(path, "select name from sqlite_master where type = 'table'").flatten

    assert_includes tables, "widgets"
    assert_includes tables, "gadgets"
    assert_not_includes tables, "stale"
    assert seeded
  ensure
    ActiveRecord::Base.connection_handler.clear_all_connections!(:all)
  end

  test ".scratch_copy copies the database, even while it is open, and keeps an existing copy" do
    seed_things
    held = SQLite3::Database.new(@dev_db)
    Db.scratch_copy(@dev_db, scratch_target)

    assert_equal [ [ "ada" ] ], query(scratch_target, "select name from things")

    held.execute("insert into things values ('grace')")
    Db.scratch_copy(@dev_db, scratch_target)

    assert_equal [ [ 1 ] ], query(scratch_target, "select count(*) from things")
    Db.scratch_copy(@dev_db, scratch_target, fresh: true)

    assert_equal [ [ 2 ] ], query(scratch_target, "select count(*) from things")
    held.close
  end

  test ".scratch_copy starts empty when there is no source" do
    seed_things
    Db.scratch_copy(File.join(@dir, "none.sqlite3"), scratch_target)

    assert_path_exists scratch_target
  end

  test ".scratchable? refuses an app with a tenanted database" do
    tenant = ActiveRecord::DatabaseConfigurations::HashConfig.new(
      "development", "tenant", { adapter: "sqlite3", database: "storage/development/%{tenant}.sqlite3", tenanted: true }
    )

    assert Db.scratchable?([ @config ])
    assert_not Db.scratchable?([ @config, tenant ])
  end

  test ".reset! leaves tenanted models alone: they have no connection outside a tenant" do
    model = Class.new(ActiveRecord::Base) do
      def self.name = "TenantedThing"
      def self.tenanted? = true
    end
    model.define_singleton_method(:reset_column_information) { raise "no tenant" }

    assert_equal @dev_db, Db.reset!(@config, root: @dir, schema_path: File.join(@dir, "none.rb"))
  ensure
    ActiveRecord::Base.connection_handler.clear_all_connections!(:all)
  end

  test ".sqlite_path is the config's file, absolute from the root" do
    rel = ActiveRecord::DatabaseConfigurations::HashConfig.new("development", "primary", { adapter: "sqlite3", database: "storage/development.sqlite3" })

    assert_equal "/app/storage/development.sqlite3", Db.sqlite_path(rel, "/app")
  end

  private
    def query(file, sql)
      db = SQLite3::Database.new(file)
      db.execute(sql)
    ensure
      db&.close
    end

    def seed_things
      query(@dev_db, "create table things (name text)")
      query(@dev_db, "insert into things values ('ada')")
    end

    def scratch_target = File.join(@dir, "tmp/cnfs/development.sqlite3")
end
