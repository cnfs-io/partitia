require_relative "lib/partitia/iam/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-iam"
  spec.version     = File.read(File.expand_path("../VERSION", File.realpath(__dir__))).strip # the repo's, lockstep (realpath: gem-local links)
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "https://github.com/cnfs-io/partitia"
  spec.summary     = "Identity for partitia apps: accounts, principals, credentials, IdP links, root bootstrap."
  spec.description = "Accounts, principals (human and machine), credentials, identity links to an IdP, " \
                     "and the root principal's bootstrap. Headless (ADR 0008): its surface is models, " \
                     "services and the Authenticatable concern the host mixes into its controllers."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.4"

  # Never rubygems.org: the private gem server cnfs release pushes to (cnfs gems; --to sets it)
  spec.metadata["allowed_push_host"] = ENV.fetch("CNFS_GEMS_PUSH_HOST", "http://localhost:9292/private")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/cnfs-io/partitia/tree/main/iam"
  spec.metadata["changelog_uri"] = "https://github.com/cnfs-io/partitia/blob/main/CHANGELOG.md"

  # The engine catalog (partitia ARCHITECTURE §9), read by cnfs's recipe resolver and
  # `cnfs engine list`: what this engine needs (gem names), the apps it fits (single, multi,
  # any), where its tables go in a multi-tenant app, what it provides (tags), which installers
  # run before its own, and a note. Lists are space-separated; a missing key is none.
  spec.metadata["partitia.requires"] = "partitia-support"
  spec.metadata["partitia.tenancy"] = "any"
  spec.metadata["partitia.tables"] = "tenant"
  spec.metadata["partitia.provides"] = "principals accounts root-bootstrap"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", "~> 8.1", ">= 8.1.4"
  # Config base (Partitia::Support::Config) + the migration-path plugin registry.
  spec.add_dependency "partitia-support", "= #{spec.version}"
  # Optional, detected at runtime with defined? and deliberately NOT declared:
  # partitia-tenanted (after_provision seeding, tenant account handle) and
  # partitia-dev (console shortcuts).
  # Headless (ADR 0008): no front-end gems (turbo, stimulus, importmap, tailwind).
end
