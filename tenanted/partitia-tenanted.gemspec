require_relative "lib/partitia/tenanted/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-tenanted"
  spec.version     = Partitia::Tenanted::VERSION
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "TODO"
  spec.summary     = "Multi-tenant support for CNFS Rails apps (database-per-tenant)."
  spec.description = "Provides the tenant layer for CNFS apps built on " \
                    "activerecord-tenanted: a global Tenant registry, tenant " \
                    "provisioning, the reserved platform database, request tenant " \
                    "resolution and migration status across tenant databases. " \
                    "Headless: the tenant console is in partitia-ui."
  spec.license     = "MIT"

  # Prevent pushing this gem to RubyGems.org. To allow pushes either set the "allowed_push_host"
  # to allow pushing to a single host or delete this section to allow pushing to any host.
  spec.metadata["allowed_push_host"] = "TODO: Set to 'http://mygemserver.com'"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "TODO: Put your gem's public repo URL here."
  spec.metadata["changelog_uri"] = "TODO: Put your gem's CHANGELOG.md URL here."

  # The engine catalog (partitia ARCHITECTURE §9), read by cnfs's recipe resolver and
  # `cnfs engine list`: what this engine needs (gem names), the apps it fits (single, multi,
  # any), where its tables go in a multi-tenant app, what it provides (tags), which installers
  # run before its own, and a note. Lists are space-separated; a missing key is none.
  spec.metadata["partitia.requires"] = "partitia-support"
  spec.metadata["partitia.tenancy"] = "multi"
  spec.metadata["partitia.tables"] = "global"
  spec.metadata["partitia.provides"] = "tenancy tenant-resolution tenant-provisioning platform-database"
  spec.metadata["partitia.notes"] = "Makes the app multi-tenant: its installer rewrites a stock database.yml, so it runs first"

  spec.required_ruby_version = ">= 3.4"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", ">= 8.1.3"

  # The per-tenant database engine this gem builds on.
  spec.add_dependency "activerecord-tenanted", "~> 0.9.0"

  # Lean CNFS foundation: provides the pre-boot tenant migration-path registry
  # that this engine registers its db/migrate path with.
  spec.add_dependency "partitia-support"

  # Headless (ADR 0008): no front-end gems. The tenant console is partitia-ui's.

  # NOTE: partitia-dev is intentionally NOT a dependency. The tenant-aware Pry
  # console helpers activate only when partitia-dev happens to be loaded
  # (development/test), detected via defined?(Partitia::Dev). Multi-tenancy and
  # console tooling are orthogonal; an app can use one without the other.
end
