require_relative "lib/partitia/iam/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-iam"
  spec.version     = Partitia::Iam::VERSION
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "TODO"
  spec.summary     = "TODO: Summary of Partitia::Iam."
  spec.description = "TODO: Description of Partitia::Iam."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.2"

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
  spec.metadata["partitia.tenancy"] = "any"
  spec.metadata["partitia.tables"] = "tenant"
  spec.metadata["partitia.provides"] = "principals accounts root-bootstrap"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", ">= 8.1.3"
  # Config base (Partitia::Support::Config) + the migration-path plugin registry.
  spec.add_dependency "partitia-support"
  # Optional, detected at runtime with defined? and deliberately NOT declared:
  # partitia-tenanted (after_provision seeding, tenant account handle) and
  # partitia-dev (console shortcuts).
  # Headless (ADR 0008): no front-end gems (turbo, stimulus, importmap, tailwind).
end
