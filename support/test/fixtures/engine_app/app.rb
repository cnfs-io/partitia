# A Rails app for engine_app_test.rb, run in its own process: engines that include
# Partitia::Support::Engine (and one that doesn't), the database.yml SCENARIO names
# (config/database_<scenario>.yml); prints what support sees after boot as JSON, or the
# boot error.
require "json"
require "rails"
require "active_record/railtie"
require "partitia/support"

ENV.delete("DATABASE_URL")
FIXTURE = __dir__

module Fam
  module Alpha
    class Engine < ::Rails::Engine
      config.root = File.join(FIXTURE, "engines/alpha")
      include Partitia::Support::Engine
    end
  end
end

module Partitia
  module Beta
    class Engine < ::Rails::Engine
      config.root = File.join(FIXTURE, "engines/beta")
      include Partitia::Support::Engine
    end
  end
end

# Not of the family: never one of support's engines
module Outside
  class Engine < ::Rails::Engine
    config.root = File.join(FIXTURE, "engines/alpha")
  end
end

if ENV["SCENARIO"] == "tenanted"
  module Partitia
    module Tenancy
      class Engine < ::Rails::Engine
        config.root = File.join(FIXTURE, "engines/tenancy")
        include Partitia::Support::Engine
        paths.add "db/global_migrate"
        migration_scopes tenant: "db/migrate", global: "db/global_migrate"
      end
    end
  end
end

# A gem's config with a production check (Partitia::Support::Config), which support's railtie
# verifies after boot: PROBE_KEY=literal fails it
class ProbeConfig < Partitia::Support::Config
  config_name :probe
  attr_config key: "real"
  production_check("key is the literal") { key != "literal" }
end

class EngineApp < Rails::Application
  config.root = FIXTURE
  config.logger = Logger.new($stdout)
  config.secret_key_base = "x" * 64
  config.eager_load = false
  config.active_support.deprecation = :silence
  config.paths["config/database"] = File.join(FIXTURE, "config/database_#{ENV.fetch('SCENARIO')}.yml")
end

def relative(paths) = paths.map { |path| path.delete_prefix("#{FIXTURE}/") }

def error_of
  yield
  nil
rescue => e
  { error: e.class.name, message: e.message }
end

begin
  EngineApp.initialize!
rescue => e
  puts JSON.generate(error: e.class.name, message: e.message)
  exit
end

late = error_of do
  Module.new.const_set(:Engine, Class.new(::Rails::Engine) { include Partitia::Support::Engine })
end

puts JSON.generate(
  engines: Partitia::Support.engines.map(&:name),
  families: Partitia::Support.component_namespaces.to_a.sort,
  tag: Partitia::Support.component_tag("Fam::Alpha::Thing"),
  scopes: Partitia::Support.migration_scopes,
  paths: Partitia::Support.migrations_paths.transform_values { |paths| relative(paths) },
  config: ActiveRecord::Base.configurations.configs_for(env_name: Rails.env).to_h { |c| [ c.name, relative(Array(c.migrations_paths)) ] },
  factories: relative(Partitia::Support.factory_paths),
  seeds: relative(Partitia::Support.seed_files),
  seed_schemas: Partitia::Support::Seeds.schemas.map { |schema| [ schema.owner, schema.entries.map(&:file) ] },
  frozen: Partitia::Support.frozen?,
  late: late,
  unknown: error_of { Partitia::Support.migrations_paths_yaml(:nope) }
)
