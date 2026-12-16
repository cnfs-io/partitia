require "partitia/dev/db"
require "sqlite3"

RSpec.describe Partitia::Dev::Db do
  around do |example|
    Dir.mktmpdir("partitia-dev-db") do |dir|
      @dir = dir
      example.run
    end
  end

  let(:migrations) do
    File.join(@dir, "migrate").tap do |m|
      FileUtils.mkdir_p(m)
      File.write(File.join(m, "20260101000000_create_widgets.rb"), <<~RUBY)
        class CreateWidgets < ActiveRecord::Migration[8.1]
          def change
            create_table(:widgets) { |t| t.string :name }
          end
        end
      RUBY
    end
  end

  let(:dev_db) { File.join(@dir, "development.sqlite3") }

  def query(file, sql)
    db = SQLite3::Database.new(file)
    db.execute(sql)
  ensure
    db&.close
  end

  let(:config) do
    ActiveRecord::DatabaseConfigurations::HashConfig.new(
      "development", "primary", { adapter: "sqlite3", database: dev_db, migrations_paths: migrations }
    )
  end

  describe ".rebuild_schema!" do
    it "dumps the schema the migrations make, and never opens the development database" do
      path = described_class.rebuild_schema!(config, schema_path: File.join(@dir, "db/schema.rb"))
      schema = File.read(path)
      expect(schema).to include('create_table "widgets"', 'version: 2026_01_01_000000')
      expect(File).not_to exist(dev_db)
    end
  end

  describe ".reset!" do
    it "makes a new file: the schema, the migrations it lacks, then the seed" do
      schema = described_class.rebuild_schema!(config, schema_path: File.join(@dir, "db/schema.rb"))
      File.write(File.join(migrations, "20260102000000_create_gadgets.rb"), <<~RUBY)
        class CreateGadgets < ActiveRecord::Migration[8.1]
          def change
            create_table(:gadgets)
          end
        end
      RUBY
      query(dev_db, "create table stale (x int)")
      seeded = false
      path = described_class.reset!(config, root: @dir, schema_path: schema, seed: -> { seeded = true })
      tables = query(path, "select name from sqlite_master where type = 'table'").flatten
      expect(tables).to include("widgets", "gadgets")
      expect(tables).not_to include("stale")
      expect(seeded).to be(true)
    ensure
      ActiveRecord::Base.connection_handler.clear_all_connections!(:all)
    end
  end

  describe ".scratch_copy" do
    before do
      query(dev_db, "create table things (name text)")
      query(dev_db, "insert into things values ('ada')")
    end

    let(:target) { File.join(@dir, "tmp/cnfs/development.sqlite3") }

    it "copies the database, even while it is open, and keeps an existing copy" do
      held = SQLite3::Database.new(dev_db)
      described_class.scratch_copy(dev_db, target)
      expect(query(target, "select name from things")).to eq([ [ "ada" ] ])

      held.execute("insert into things values ('grace')")
      described_class.scratch_copy(dev_db, target)
      expect(query(target, "select count(*) from things")).to eq([ [ 1 ] ])
      described_class.scratch_copy(dev_db, target, fresh: true)
      expect(query(target, "select count(*) from things")).to eq([ [ 2 ] ])
      held.close
    end

    it "starts empty when there is no source" do
      described_class.scratch_copy(File.join(@dir, "none.sqlite3"), target)
      expect(File).to exist(target)
    end
  end

  describe ".sqlite_path" do
    it "is the config's file, absolute from the root" do
      rel = ActiveRecord::DatabaseConfigurations::HashConfig.new("development", "primary", { adapter: "sqlite3", database: "storage/development.sqlite3" })
      expect(described_class.sqlite_path(rel, "/app")).to eq("/app/storage/development.sqlite3")
    end
  end
end
