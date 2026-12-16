require_relative "lib/partitia/dev/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-dev"
  spec.version     = File.read(File.expand_path("../VERSION", File.realpath(__dir__))).strip # the repo's, lockstep (realpath: gem-local links)
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "https://github.com/cnfs-io/partitia"
  spec.summary     = "Console ergonomics and generators for partitia apps and engines."
  spec.description = "Rails' own IRB console, subclassed: model shortcuts, commands, prompt segments " \
                     "and a project-reset workflow that each partitia gem contributes declaratively; " \
                     "and the generators for a family's engines. Console-only: inert in web and job " \
                     "processes."
  spec.license     = "MIT"

  # Never rubygems.org: the private gem server cnfs release pushes to (cnfs gems; --to sets it)
  spec.metadata["allowed_push_host"] = ENV.fetch("CNFS_GEMS_PUSH_HOST", "http://localhost:9292/private")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/cnfs-io/partitia/tree/main/dev"
  spec.metadata["changelog_uri"] = "https://github.com/cnfs-io/partitia/blob/main/CHANGELOG.md"

  # The engine catalog (partitia ARCHITECTURE §9), read by cnfs's recipe resolver and
  # `cnfs engine list`: what this engine needs (gem names), the apps it fits (single, multi,
  # any), where its tables go in a multi-tenant app, what it provides (tags), which installers
  # run before its own, and a note. Lists are space-separated; a missing key is none.
  spec.metadata["partitia.tenancy"] = "any"
  spec.metadata["partitia.tables"] = "none"
  spec.metadata["partitia.provides"] = "console-helpers"
  spec.metadata["partitia.groups"] = "development test"
  spec.metadata["partitia.notes"] = "Console tooling, loaded by rails console only: no installer (ARCHITECTURE Q1)"

  spec.required_ruby_version = ">= 3.4"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", "~> 8.1", ">= 8.1.4"

  # The console is Rails' own IRB console (railties brings irb); amazing_print for `ap`.
  spec.add_dependency "amazing_print", "~> 2.0"
end
