require "fileutils"
require "tmpdir"

module Partitia
  module Dev
    # The development database chores an engine's dummy (or an app) repeats, as the rake tasks
    # partitia:dev:schema, :scratch and :reset (lib/tasks/partitia_dev_tasks.rake), which cnfs's
    # `cnfs db` runs. Plain ActiveRecord: nothing here needs a booted app, so the specs run it
    # against a bare SQLite config.
    module Db
      module_function

      # db/schema.rb from the migrations alone: every migration run on a throwaway SQLite
      # database, then dumped to the config's schema path. The development database is never
      # opened, so a stale or hand-edited one cannot leak into the schema.
      def rebuild_schema!(db_config, schema_path:)
        previous = begin
          ActiveRecord::Base.connection_db_config
        rescue ActiveRecord::ConnectionNotDefined
          nil
        end
        Dir.mktmpdir("partitia-schema") do |dir|
          throwaway = ActiveRecord::DatabaseConfigurations::HashConfig.new(
            db_config.env_name, db_config.name,
            db_config.configuration_hash.merge(adapter: "sqlite3", database: File.join(dir, "schema.sqlite3"))
          )
          ActiveRecord::Base.establish_connection(throwaway)
          verbose = ActiveRecord::Migration.verbose
          ActiveRecord::Migration.verbose = false
          ActiveRecord::Base.connection_pool.migration_context.migrate
          ActiveRecord::Migration.verbose = verbose
          FileUtils.mkdir_p(File.dirname(schema_path))
          File.open(schema_path, "w") { |f| ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, f) }
        ensure
          ActiveRecord::Base.establish_connection(previous) if previous
        end
        schema_path
      end

      # A copy of the SQLite database at +source+, at +target+, made with SQLite's backup API, so
      # it is consistent even while a server has the source open. An existing copy is kept
      # unless +fresh+; with no source the copy starts empty. Returns the target.
      def scratch_copy(source, target, fresh: false)
        return target if File.exist?(target) && !fresh

        require "sqlite3"
        FileUtils.mkdir_p(File.dirname(target))
        %W[#{target} #{target}-wal #{target}-shm].each { |f| FileUtils.rm_f(f) }
        dest = SQLite3::Database.new(target)
        if source && File.exist?(source)
          src = SQLite3::Database.new(source, readonly: true)
          backup = SQLite3::Backup.new(dest, "main", src, "main")
          backup.step(-1)
          backup.finish
          src.close
        end
        dest.close
        target
      end

      # Whether one scratch file can stand in for these databases. Not a multi-tenant app's:
      # DATABASE_URL replaces only a database named primary, so what runs "on the scratch copy"
      # would write to the real global and tenant databases.
      def scratchable?(db_configs)
        db_configs.none? { |config| config.configuration_hash[:tenanted] }
      end

      # A fresh database for the config: its SQLite file (and -wal, -shm) removed, the schema
      # loaded, the migrations the schema lacks run, then +seed+ called. Done here rather than
      # through db:reset, whose schema:load also visits the test database (and, under
      # DATABASE_URL, did not load into the file it had just created).
      def reset!(db_config, root:, schema_path:, seed: nil)
        path = sqlite_path(db_config, root)
        raise ArgumentError, "#{db_config.database}: not a SQLite file" unless path

        ActiveRecord::Base.connection_handler.clear_all_connections!(:all)
        %W[#{path} #{path}-wal #{path}-shm].each { |f| FileUtils.rm_f(f) }
        FileUtils.mkdir_p(File.dirname(path))
        ActiveRecord::Base.establish_connection(db_config)
        ActiveRecord::Schema.verbose = false
        load(schema_path) if File.exist?(schema_path)
        ActiveRecord::Base.connection_pool.migration_context.migrate
        # A tenanted model has no connection outside a tenant, and no columns cached from this one
        ActiveRecord::Base.descendants.reject { |model| model.try(:tenanted?) }.each(&:reset_column_information)
        seed&.call
        path
      end

      # The SQLite file a config names, absolute (relative paths are the app root's)
      def sqlite_path(db_config, root)
        db = db_config.database.to_s
        return nil if db.empty? || db == ":memory:"

        File.expand_path(db.delete_prefix("sqlite3:"), root.to_s)
      end
    end
  end
end
