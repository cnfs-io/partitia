require_relative "lib/partitia/cognito/version"

Gem::Specification.new do |spec|
  spec.name        = "partitia-cognito"
  spec.version     = File.read(File.expand_path("../VERSION", File.realpath(__dir__))).strip # the repo's, lockstep (realpath: gem-local links)
  spec.authors     = [ "Robert Roach" ]
  spec.email       = [ "rjayroach@gmail.com" ]
  spec.homepage    = "https://github.com/cnfs-io/partitia"
  spec.summary     = "The OIDC sign-in broker for partitia apps (authorization code, PKCE, Authentik first)."
  spec.description = "An isolated engine that runs the OIDC authorization-code flow (PKCE, " \
                     "RS256-pinned ID-token verification) against a registry of providers, and hands " \
                     "the verified assertion to the host's identity resolver (partitia-iam's). It " \
                     "stores no identities and owns no tables."
  spec.license     = "MIT"
  spec.required_ruby_version = ">= 3.4"

  # Never rubygems.org: the private gem server cnfs release pushes to (cnfs gems; --to sets it)
  spec.metadata["allowed_push_host"] = ENV.fetch("CNFS_GEMS_PUSH_HOST", "http://localhost:9292/private")

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/cnfs-io/partitia/tree/main/cognito"
  spec.metadata["changelog_uri"] = "https://github.com/cnfs-io/partitia/blob/main/CHANGELOG.md"

  # The engine catalog (partitia ARCHITECTURE §9), read by cnfs's recipe resolver and
  # `cnfs engine list`: what this engine needs (gem names), the apps it fits (single, multi,
  # any), where its tables go in a multi-tenant app, what it provides (tags), which installers
  # run before its own, and a note. Lists are space-separated; a missing key is none.
  spec.metadata["partitia.requires"] = "partitia-support"
  spec.metadata["partitia.tenancy"] = "any"
  spec.metadata["partitia.tables"] = "none"
  spec.metadata["partitia.provides"] = "sign-in oidc"
  spec.metadata["partitia.install_after"] = "partitia-iam"
  spec.metadata["partitia.notes"] = "Its installer points identity_resolver at partitia-iam; without iam the host sets it"
  # The pcm service this engine needs (ARCHITECTURE §9): `pcm up authentik`.
  spec.metadata["partitia.services"] = "authentik"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", "~> 8.1", ">= 8.1.4"
  # Config base (Partitia::Support::Config), Logging and Instrumentable.
  spec.add_dependency "partitia-support", "= #{spec.version}"
  # partitia-iam is NOT a dependency: the host wires identity_resolver to
  # Partitia::Iam::Resolution (ADR 0004); the broker never references Iam.
  # OIDC/JWT verification (ID-token signature, iss/aud/exp/nonce). Do not
  # hand-roll JWT/JWKS validation (Plan 003 WS2).
  spec.add_dependency "jwt", "~> 3.1"
end
