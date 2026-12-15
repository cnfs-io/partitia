require_relative "lib/partitia/ui/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-ui"
  spec.version     = Partitia::Ui::VERSION
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "TODO"
  spec.summary     = "partitia's UI: operator screens and the default shell (Phlex, RubyUI)."
  spec.description = "The tenant console and the default shell over partitia's headless engines (ADR 0008)."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.3"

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
  spec.metadata["partitia.tables"] = "none"
  spec.metadata["partitia.provides"] = "operator-screens tenant-console shell"
  spec.metadata["partitia.notes"] = "Needs Tailwind in the app (tailwindcss-rails; cnfs new adds it); the tenant console needs partitia-tenanted"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", ">= 8.1.3"
  # The plugin registry: registering puts app/components on Partitia::Support.source_paths (Tailwind).
  spec.add_dependency "partitia-support"
  # Phlex and RubyUI (ADR 0008). ruby_ui is here for its generator: partitia:ui:install
  # copies the components the screens use into the app (app/components/ruby_ui), RubyUI's
  # way; tailwind_merge is what those components require at runtime. No turbo, stimulus,
  # importmap or Tailwind gem: the app's front end is the app's (its Tailwind compiles
  # partitia-ui's classes through app/assets/tailwind/partitia_ui/engine.css).
  spec.add_dependency "phlex-rails", "~> 2.4"
  spec.add_dependency "ruby_ui", "~> 1.6"
  spec.add_dependency "tailwind_merge", "~> 1.5"
  # Lists' pages (Partitia::Ui::List#pagy): Pagy::Offset, which RubyUI's DataTablePagination
  # reads through its pagy adapter
  spec.add_dependency "pagy", "~> 43.0"
end
