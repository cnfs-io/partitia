require_relative "lib/partitia/anfs/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-anfs"
  spec.version     = File.read(File.expand_path("../VERSION", File.realpath(__dir__))).strip # the repo's, lockstep (realpath: gem-local links)
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "https://github.com/cnfs-io/partitia"
  spec.summary     = "anfs's records in a Rails app: a thin adapter over anfs-model, anfs's ActiveModel models of its toolkit API."
  spec.description = "A headless engine over anfs-model and anfs-sdk, the models and the Ruby client anfs ships for " \
                     "its toolkit API (anfs rpc): one shared client per process (the SDK's kept socket), configured " \
                     "through anyway_config, the grant checked before a write, each call a span and each write a " \
                     "Rails.event, the models' errors mapped to HTTP statuses. It owns no models and no tables."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.4"

  # Never rubygems.org: the private gem server cnfs release pushes to (cnfs gems; --to sets it)
  spec.metadata["allowed_push_host"] = ENV.fetch("CNFS_GEMS_PUSH_HOST", "http://localhost:9292/private")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/cnfs-io/partitia/tree/main/anfs"
  spec.metadata["changelog_uri"] = "https://github.com/cnfs-io/partitia/blob/main/CHANGELOG.md"

  # The engine catalog (partitia ARCHITECTURE §9), read by cnfs's recipe resolver and
  # `cnfs engine list`: what this engine needs (gem names), the apps it fits (single, multi,
  # any), where its tables go in a multi-tenant app, what it provides (tags), which installers
  # run before its own, and a note. Lists are space-separated; a missing key is none.
  spec.metadata["partitia.requires"] = "partitia-support"
  spec.metadata["partitia.tenancy"] = "any"
  spec.metadata["partitia.tables"] = "none"
  spec.metadata["partitia.provides"] = "anfs toolkit-api"
  spec.metadata["partitia.notes"] = "Talks to the anfs on the app's host (its toolkit API, read grant by default); anfs-sdk and anfs-model are not on a gem server yet"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", "~> 8.1", ">= 8.1.4"
  # Config base (Partitia::Support::Config), Logging and Instrumentable.
  spec.add_dependency "partitia-support", "= #{spec.version}"
  # anfs's Ruby client of its toolkit API, released with anfs at anfs's version. Pinned to the
  # anfs line this engine was built for (anfs-g61vs: "Partitia pins the anfs release"): the
  # SDK's own check then refuses an anfs of another MAJOR.MINOR.
  spec.add_dependency "anfs-sdk", "~> 0.52.0.dev"
  # anfs's models over it (anfs-sbfx0), in lockstep with the SDK
  spec.add_dependency "anfs-model", "~> 0.52.0.dev"
end
