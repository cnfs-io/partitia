require_relative "lib/partitia/support/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-support"
  spec.version     = File.read(File.expand_path("../VERSION", File.realpath(__dir__))).strip # the repo's, lockstep (realpath: gem-local links)
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "https://github.com/cnfs-io/partitia"
  spec.summary     = "Lean foundation primitives for the CNFS gem family."
  spec.description = "The active_support analogue for CNFS: dependency-light, " \
                    "environment-agnostic primitives (e.g. the tenant migration-path " \
                    "registry) that other CNFS gems and apps can depend on freely. " \
                    "Console/debugging tooling lives separately in partitia-dev."
  spec.license     = "MIT"

  # Never rubygems.org: the private gem server cnfs release pushes to (cnfs gems; --to sets it)
  spec.metadata["allowed_push_host"] = ENV.fetch("CNFS_GEMS_PUSH_HOST", "http://localhost:9292/private")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/cnfs-io/partitia/tree/main/support"
  spec.metadata["changelog_uri"] = "https://github.com/cnfs-io/partitia/blob/main/CHANGELOG.md"

  # The engine catalog (partitia ARCHITECTURE §9), read by cnfs's recipe resolver and
  # `cnfs engine list`: what this engine needs (gem names), the apps it fits (single, multi,
  # any), where its tables go in a multi-tenant app, what it provides (tags), which installers
  # run before its own, and a note. Lists are space-separated; a missing key is none.
  spec.metadata["partitia.tenancy"] = "any"
  spec.metadata["partitia.tables"] = "none"
  spec.metadata["partitia.provides"] = "config logging instrumentation plugin-registry migration-registry navigation feature-flags system-pages urns storage-paths model-extensions events redaction tracing error-tracking dashboards"
  spec.metadata["partitia.install_after"] = "partitia-tenanted"

  spec.required_ruby_version = ">= 3.4"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib,dashboards}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "activesupport", "~> 8.1", ">= 8.1.4"
  # anyway_config fits the charter: environment-agnostic, no Rails dependency,
  # usable pre-boot (its very purpose is resolving config before/without Rails).
  # Provides the Partitia::Support::Config base class every CNFS gem derives its
  # config classes from (YAML -> credentials -> ENV resolution, typed attrs).
  spec.add_dependency "anyway_config", "~> 2.8" # 2.8: per-class configuration_sources
  # Telemetry (support D7): the OpenTelemetry API only, a no-op until the app configures an SDK
  # (partitia:support:telemetry adds it); the semantic conventions; OTel's ActiveSupport
  # subscriber for the notification -> span bridge (API only too).
  spec.add_dependency "opentelemetry-api", "~> 1.1"
  spec.add_dependency "opentelemetry-semantic_conventions", "~> 1.37"
  spec.add_dependency "opentelemetry-instrumentation-active_support", "~> 0.12"
  # Intentionally NO runtime dependency on Rails. The core value (the tenant
  # migration-path registry) is plain Ruby and must be usable pre-boot, before
  # Rails loads. The Railtie is defined only when Rails is already present
  # (see lib/partitia/support/railtie.rb), so a hard Rails runtime dep is both
  # unnecessary and would wrongly force Rails into non-Rails consumers.
  spec.add_development_dependency "rails", ">= 8.1.3"
end
