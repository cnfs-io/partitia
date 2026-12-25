# The development database chores, for an app or an engine's dummy (cnfs db runs them; they
# work without cnfs too). Partitia::Dev::Db holds the work.
require "partitia/dev/db"

namespace :partitia do
  namespace :dev do
    # The primary database config of the current environment
    primary = lambda do
      ActiveRecord::Base.configurations.configs_for(env_name: Rails.env, name: "primary") ||
        ActiveRecord::Base.configurations.configs_for(env_name: Rails.env).first
    end

    desc "Rebuild db/schema.rb from the migrations, on a throwaway database"
    task schema: :environment do
      config = primary.call
      path = ActiveRecord::Tasks::DatabaseTasks.schema_dump_path(config)
      Partitia::Dev::Db.rebuild_schema!(config, schema_path: path)
      puts "SCHEMA=#{path}"
    end

    desc "Copy the development database to a scratch file (SCRATCH=path, default tmp/cnfs/development.sqlite3; FRESH=1 copies again)"
    task scratch: :environment do
      unless Partitia::Dev::Db.scratchable?(ActiveRecord::Base.configurations.configs_for(env_name: "development", include_hidden: true))
        abort "partitia:dev:scratch: a multi-tenant app has no scratch copy (DATABASE_URL replaces only a database named primary)"
      end
      dev = ActiveRecord::Base.configurations.configs_for(env_name: "development", name: "primary") ||
        ActiveRecord::Base.configurations.configs_for(env_name: "development").first
      source = dev && Partitia::Dev::Db.sqlite_path(dev, Rails.root)
      target = File.expand_path(ENV.fetch("SCRATCH", "tmp/cnfs/development.sqlite3"), Rails.root)
      abort "partitia:dev:scratch: the scratch copy is the development database itself" if source == target
      Partitia::Dev::Db.scratch_copy(source, target, fresh: ENV["FRESH"] == "1")
      puts "SCRATCH=#{target}"
      puts "DATABASE_URL=sqlite3:#{target}"
    end

    desc "Reset the database: a new file, the schema loaded, what it lacks migrated, seeded (the test database left alone)"
    task reset: :environment do
      config = primary.call
      path = Partitia::Dev::Db.reset!(
        config, root: Rails.root,
        schema_path: ActiveRecord::Tasks::DatabaseTasks.schema_dump_path(config),
        seed: -> { Rails.application.load_seed }
      )
      puts "RESET=#{path}"
    end
  end
end
