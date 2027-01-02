# AGENTS.md — partitia

The Rails engines CNFS apps are built from: support (with telemetry), dev, tenanted, iam, signin, ui,
anfs (anfs's toolkit API, over anfs-sdk).
One gem per directory (`<dir>/partitia-<dir>.gemspec`, module `Partitia::<Name>`).

Read first:

- Plans live in the cnfs docs repo (cnfs-io/docs, `~/spaces/cnfs/cnfs-dev/docs`, project
  `cnfs`, chorus format 2): a unit per gem (`units/<gem>.md`: objective, decisions), items,
  ROADMAP.md, and the gems' old progress logs (`units/<gem>.progress.md`). Its AGENTS.md says
  how to work there. ADRs are its `adrs/`; `archive/` is history, not maintained.
- `ARCHITECTURE.md` — the layers and the engine contract every engine meets; `DIAGRAMS.md` pictures them.
- `<gem>/AGENTS.md` where a gem has one, then its `README.md`.

Working here:

- Each gem stands alone: `cd <gem> && bin/rails test` (`bundle exec rake test` where a gem has no
  `bin/rails`), `bin/rubocop`; `cnfs test -r` runs every gem's. Siblings resolve through Gemfile
  `path:` entries; from elsewhere through gem-local.
- Apps and engines are made and run with `cnfs`: `cnfs new`, `cnfs server`, `cnfs engine new`.
- Check RubyGems before building a utility. Before writing general-purpose infrastructure
  (soft delete, auditing and versioning, state machines, pagination, money, search, rate
  limiting, file handling, ...), look for a maintained gem: a release within about 18 months,
  an active repository, a manageable issue count, broad use. Prefer it over our own code
  unless it conflicts with a partitia convention (events, Phlex screens, engine boundaries) or
  costs more than it saves. Prefer database-agnostic gems: our apps run SQLite
  (activerecord-tenanted supports only SQLite). Record the choice and the alternatives
  weighed in the gem's README or the docs repo, including a decision to build it ourselves.
- Avoid `default_scope`: it applies everywhere unseen (associations, joins, counts,
  validations) and `unscoped` drops every scope. Use a named scope, called where it applies.
- Cross-cutting first: before building something in one engine or app, ask whether partitia's
  gems, appwork's engines and the apps would all want it (rate limiting, redaction, an HTTP
  client with timeouts, an installer or console helper). If so, it is a strong candidate for
  partitia-support (or a partitia gem of its own when it needs a dependency support must not
  carry): a seam the engine uses and the app configures in one place, the engine keeping only
  its use of it. Say so to the person and file it in the docs repo's `support` unit rather
  than building it locally (support's D6).
- Commits: on a branch (chorus guards main), the person reviews and pushes. A commit for a
  catalog row carries the trailer `Chorus-Item: <unit>#<slug>`, for an item `Chorus-Item:
  <id>` (the docs repo's AGENTS.md). New work is `chorus new item` in the docs repo, never a
  plan file here.

## For reviewers and auditors

What partitia is, so a review judges it as what it is (the `cnfs-audit` skill reads this first):

- **A framework, not a product.** Many CNFS apps are built on these gems; LGAT (schools) is
  only the first. Judge a default by whether it is safe for most apps. An app tunes its own:
  one product's needs (a school behind one NAT address, a tenant count) are that app's config,
  not a defect here.
- **Load to assume:** the busiest likely consumer, a multi-tenant SaaS with many tenants and
  users, several Puma workers with threads, and job processes. Shared process state, auth and
  anything crossing tenants is where a mistake costs most.
- **Meant to be overridden by the app:**
  - every gem's config (anyway_config: `config/partitia_<gem>.yml`, credentials,
    `PARTITIA_<GEM>_*`);
  - rate limits (`config/partitia_rate_limits.yml`, `limits.<name>`);
  - the actor and sign-in seams (`Partitia::Support.current_actor`, `.sign_in_path`);
  - signin's after-sign-in and after-sign-out paths and its before-sign-in hook;
  - the model extension interface (`extension_point`, `extend_model`, `on_event`);
  - ui's `host_fields`;
  - tenanted's resolvers and `on_tenant_destroy`.
- **Decided, not gaps** (the docs repo's `units/support.md`, D1-D10, and each gem's unit):
  - SQLite only, one database per tenant (activerecord-tenanted);
  - no `default_scope`, no soft delete;
  - Minitest;
  - `Rails.event` is not durable, so subscribers enqueue jobs;
  - seeds go through the models, not fixtures;
  - services (authentik, telemetry) are the app's, brought up by `cnfs up`, never declared by a gem.
- **Domain notes and ADRs** go to the cnfs docs repo, never into this repo: the glossary and decisions to the unit (`units/<gem>.md`), ADRs to its `adrs/`. Skills that default to `docs/adr/`, `GLOSSARY.md` or `CONTEXT.md` here (domain-modeling, grill-with-docs) write there instead.
- **Known work** is in the docs repo: `chorus list --unit <gem>`. A finding an item covers is
  known, not new.

## What an agent needs to know

Gems, tests and CI:

- Tests are Minitest (support D10): `test/test_helper.rb`, the host app in `test/dummy`,
  FactoryBot's factories in `lib/<family>/<engine>/factories` (shipped; the dummy host's own in
  `test/factories`), `ActiveSupport::TestCase` with `test "..."` and
  `setup`, minitest-mock's `stub`; `COVERAGE=1` for SimpleCov. RuboCop's rubocop-minitest
  settings are the repo's `.rubocop-base.yml`, which every gem's `.rubocop.yml` inherits.
- A fresh checkout has no test databases. Rails dummies load their schema through
  `rails/test_help` (`maintain_test_schema`), required by `test/test_helper.rb`; a new engine
  (`cnfs engine new`) has it.
- Lockfiles carry `arm64-darwin`, `x86_64-linux-gnu` and `aarch64-linux-gnu`; a new gem's
  lockfile needs `bundle lock --add-platform x86_64-linux-gnu aarch64-linux-gnu` or CI cannot
  install its native gems.
- A gemspec without `required_ruby_version` makes RuboCop parse it as Ruby 2.7 and report
  `Lint/Syntax` on modern code.
- CI's Ruby is `RUBY_VERSION` at the top of `.github/workflows/ci.yml`; keep it the Ruby the tests
  were run on. `cnfs ci [gem...]` runs what CI runs (fresh clone, frozen bundle, tests, rubocop)
  in pcm's `ruby-ci` job container.
- `cnfs engine check` is the contract's static check; run it after touching an engine. It warns
  on ERB views in a ui gem or an appwork engine (screens are Phlex).
- Prove an engine in a fresh `rails new` app, not only its dummy: install twice (the second run
  must leave `git status` clean), `db:prepare`, `cnfs server`, real requests. Bugs that pass
  every test show up only there.
- Install order: `partitia:tenanted:install` before anything that edits `database.yml`.
- Parallel agents share the session's scratchpad: give each its own uniquely named directory.
- Don't edit the `cnfs` script while a `cnfs` command runs: bash reads the script as it goes.
- Code reloading in development: tenanted re-applies `subtenant_of` to each engine's
  `ApplicationRecord` in `to_prepare`. In `after_initialize` a reload left iam's models on the
  global database and every sign-in callback was a 500 until the server restarted.

Services and telemetry (pcm):

- The loop is `cnfs up` (pcm up and bind the app's `services:`, then serve) → `cnfs smoke`. Grafana is
  <http://localhost:8080> (anonymous); Tempo publishes no port: query it through Grafana's
  datasource proxy (`/api/datasources/proxy/uid/tempo/api/search`) or
  `pcm exec -s grafana telemetry -- wget -qO- http://tempo:3200/...`.
- A trace shows in Tempo about 30 s after the request (5 s batch export, then the live-store);
  an empty search right after a request means wait, not broken. `smoke` polls for 120 s.
- Every request is a trace rooted at OTel's server span (`GET /up`, `GET /auth/login`), with
  the `partitia_*` spans as children (`rack_tracing`, default on, the one switch). With
  `PARTITIA_TELEMETRY_RACK_TRACING=false` only `partitia_*` events become spans and `/up` has
  no trace. Inside a `partitia_*` notification block the current span is that event's span,
  not the server span; tenanted sets `tenant.subdomain`/`tenant.handle` on the server span.
- Span attributes are `<event name>.<payload key>`
  (`span.partitia_signin.sessions_controller.callback.outcome`); the dashboards group by them.
  Tempo 3 serves TraceQL metrics from its live-store with no Prometheus: dashboards cover recent
  data only (1 h retention).
- Grafana runs TraceQL *search* panels in the browser; `/api/ds/query` answers them with "backend
  TraceQL search queries are not supported". Check metrics panels through `/api/ds/query`,
  search panels through the proxy.
- The forced error is `Rails.error.report` through `bin/rails runner`. An app made before the
  `sentry.rb` change lacks `register_error_subscriber` and reports nothing that way: add the
  line, or delete `sentry.rb` and re-run `partitia:support:telemetry`.
- GlitchTip's events for an app: `pcm exec -s web glitchtip -- ./manage.py shell -c ...` with
  `IssueEvent.objects.filter(issue__project__organization__slug="partitia",
  issue__project__slug=<slug>)`.
- Container logs: `pcm logs <service> [-s NAME] [-f] [--tail N] [--since T]`.
- The containers (authentik, glitchtip) and their provision hooks change in stack (the
  pcm-containers skill). Hooks run only through pcm: test one through a scratch pcm definition
  whose container.yml lists the service in `depends_on`, never by running the script.
- `cnfs services` never commits a secret: `CNFS_SECRETS_STORE=local` (default) writes
  `config/partitia_<engine>.local.yml` (gitignored); `fnox` pipes to `fnox set`.

Recipes and the template (`cnfs new`):

- `cnfs new <recipe> <name> [rails new options]`; `cnfs new <name>` alone is a plain `rails new`.
  A recipe is `<recipe>.yml` in `CNFS_APPS_HOME` (or `CNFS_RECIPES_PATH`), else the shipped
  `~/.config/rails/recipes/{single,multi}.yml` (cnfs `rails` package). `cnfs` hands it to the
  templates as `CNFS_RECIPE`; `lib.rb` merges it over `partitia.yml`, and `<name>.yml` over it.
- A recipe is the templates' answers: `templates.partitia.engines` (short names, `okf`, or gem
  names, `appwork-okf`), optionally `tenancy: single|multi`, `tenants` for the demo tenants,
  `seeds: <file>.rb` for demo data, and every `dev` gem answered. Any template gem left without
  an `install:` answer makes `rails new` stop and ask.
- `templates/partitia.rb` adds `partitia-<engine>` lines with
  `path: "#{partitia_gems}/partitia-<engine>"` (gem-local's home, `RUBY_LOCAL_GEMS_HOME`), so
  `Gemfile.lock` records the absolute path; it fails early when an engine is not linked
  (`gem-local build`).
- The app records its recipe in `./partitia.yml`; `cnfs template apply partitia` re-runs
  everything from it. That re-run leaving `git status` clean is the idempotency check. The
  generated layout and `/me` are written once and kept when edited (stock-only replacement).
- Proving a template change didn't change an app: generate with the old template too (a scratch
  `XDG_CONFIG_HOME` whose `rails/` is `git archive HEAD` of the templates, every other entry a
  symlink to `~/.config`) and diff tracked files; diffing against the testbed's committed apps
  also shows every earlier template change.
- `Procfile.dev` runs `tailwindcss:watch[always]`: `cnfs server` (bin/dev, foreman) often has no
  TTY, and the watcher would exit and take the server with it.

The engine catalog (each gemspec's `partitia.*` metadata, ARCHITECTURE §9):

- The catalog is the gemspecs of gem-local's links (`partitia-*`, `appwork-*`): a gemspec change
  is live at once, a new gem after `gem-local build`. `cnfs engine list` shows it; STATUS
  `invalid` says why in NOTES. A gem with no `partitia.tenancy` is not in it. Try a recipe
  without an app: `ruby ~/.config/rails/catalog.rb resolve [--tenancy multi] <engine>...`.
- Install order: an engine after its `install_after` and after what it requires, unless the
  required one installs after it (tenanted requires support; support installs after tenanted,
  which rewrites a stock `database.yml`). Ties keep the recipe's order. Don't make requires imply
  order everywhere: that is the cycle the first draft hit.
- `requires` is for gems the app must bundle and install (it covers the gemspec's
  `partitia-*`/`appwork-*` dependencies). Optional integrations (`defined?`) stay out; signin →
  iam is `install_after` plus a note.
- `tenancy`: only tenanted is `multi`. `tenancy: multi` in a recipe brings the engine that
  `provides` `tenancy`; `single` with a multi-only engine fails before anything is written.
- appwork's tables are tenant-plane (`db/migrate`): in a multi app they are in every tenant
  database (and the platform's schema); the global database holds only the tenant registry.
- A fresh app that bundles partitia-ui needs its host autoload roots guarded. gtd requires
  partitia-ui, so any recipe with gtd gets `/console` mounted.

Sign-in and tenancy:

- First sign-in: signin fails closed (`:invite_only`). Each database has one root principal;
  `bin/rails partitia:iam:bootstrap` (or `cnfs bootstrap [app] [--tenant T]`) seeds it where
  nothing did and, while root has no identity link, issues a new single-use link token
  (`LOGIN_URL=<app URL><mount>/login?link_token=…`). The first sign-in with it binds that IdP
  identity to root; each run while unclaimed invalidates the previous token. Multi:
  `TENANT=<subdomain>` (or `platform`); tenants are seeded on creation.
- Tenant sign-in needs no app wiring: tenanted selects the database at the Rack layer
  (`Partitia::Tenanted.request_handle` given to activerecord-tenanted's middleware).
- Tenant resolution runs in `ApplicationController`: `/` on a fresh app is Rails' welcome page
  and resolves nothing; check it on a controller path (an unknown subdomain 302s to
  `/tenant-unknown`). Where tenanted selected no database there is no sign-in: signin's
  `before_sign_in` hooks refuse it, and the apex answers 404 there. The apex stays untenanted on
  purpose (ADR 0003 §2). `cnfs smoke` in a multi-tenant app expects that 404 on the apex and
  checks a tenant with `--host`.
- Headless sign-in (`cnfs smoke --login` does this): `/auth/login` → Authentik's authorize →
  `/if/flow/<slug>/?<query>`; drive it through `GET/POST /api/v3/flows/executor/<slug>/?query=<that
  query, encoded>` with one cookie jar: `ak-stage-identification` (`uid_field`),
  `ak-stage-password` (`password`, on stdin), then `xak-flow-redirect` back to authorize, which
  redirects to the app's callback. No CSRF header is needed.
- The bootstrap admin's password: `pcm exec -s server authentik -- printenv
  AUTHENTIK_BOOTSTRAP_PASSWORD` (into a variable, never echoed). Never let a link token or a
  password reach a command line that is printed.
- Authentik's ID token `iss` ends in `/` and must equal the configured issuer exactly. Authentik
  `fullmatch`es regex redirect URIs; a `redirect_uri` that matches nothing (another port or
  host) is a 400 "Redirect URI Error" at authorize.
- `/me` is where signin lands after sign-in and after a failed one (the reason in
  `flash[:alert]`). `cnfs smoke --login` reads it as Phlex writes it, `id` first
  (`<dd id="principal" ...>`, any element with `id="alert"`); keep those ids.
- Remote browser: `CNFS_HOST=<server IP>` for `cnfs services`, `server`, `smoke`, `bootstrap`.
  Authentik derives the issuer from the request's `Host`, so off localhost `cnfs services`
  writes `issuer:` into `config/partitia_signin.local.yml`. Multi-tenant over an IP is not
  supported yet.
- `curl` 8.x resolves `*.localhost` to loopback by itself; no `--resolve` needed.

Screens (partitia-ui, ADR 0008):

- An engine with screens depends on `partitia-ui` (gemspec and `partitia.requires`) and follows
  partitia-ui's README, "Building screens":
  - views: `app/views/<prefix>/<name>/<resource>/<action>.rb`, class
    `<Module>::Views::<Resource>::<Action> < Partitia::Ui::View`; define `module Views` under the
    engine's module in `lib/` and push the directory in the engine:
    `initializer("<prefix>_<name>.views") { Rails.autoloaders.main.push_dir(root.join("app/views/<prefix>/<name>"), namespace: <Module>::Views) }`;
  - components: `app/components/<prefix>/<name>/*.rb`, `< Partitia::Ui::Component`; name them
    apart from the engine's models (same namespace: `MessageItem`, not `Message`); no logic in
    components;
  - controllers inherit `::ApplicationController` (the host's layout, hence the shell) and
    `render <Module>::Views::...new(...)` with plain values;
  - navigation: `Partitia::Support.navigation.add(:main, :<id>, context: %i[default tenant],
    label: "<prefix>_<name>.navigation.<id>", path: ->(view) { view.<engine route proxy>.<x>_path },
    icon: "<name Partitia::Ui::Icon knows, or add one>", order: <n>)` in an engine initializer;
  - Tailwind: `app/assets/tailwind/<engine_name>/engine.css` with
    `@source "../../../components/<prefix>/<name>"; @source "../../../views/<prefix>/<name>";`,
    and the engine's installer adds `@import "../builds/tailwind/<engine_name>";` to the app's
    `app/assets/tailwind/application.css` after `@import "tailwindcss";` (copy
    `tailwind_sources` from partitia-ui's installer). The builds file is gitignored;
  - tokens: style only with the semantic classes (`bg-primary`, `text-muted-foreground`,
    `border-border`, `bg-destructive`...); never raw colours, never a token block of your own;
  - RubyUI components beyond partitia-ui's: the engine's installer runs
    `ruby_ui:component <Name>` for the missing ones (as `generate_ruby_ui_components` does). One
    with Stimulus (DropdownMenu, Dialog) brings JS into the app: say so in the installer's output;
  - Turbo: forms answer 422 on failure and redirect with 303 after PATCH/DELETE; anything that
    leaves for another origin gets `data-turbo="false"`.
- A Turbo Stream broadcast renders a component directly:
  `Turbo::StreamsChannel.broadcast_append_to(record, target:, renderable: Component.new(...), layout: false)`
  (synchronous; a `_later` job cannot serialize a component); the page subscribes with
  `include Phlex::Rails::Helpers::TurboStreamFrom`, guarded on
  `view_context.respond_to?(:turbo_stream_from)` when turbo-rails is the host's.
- `cnfs new` with iam includes `Partitia::Iam::Authenticatable` in the app's
  `ApplicationController` (after `TenantResolution`), so engines' controllers know the principal.
- The dummy of an engine with screens is a host: its Gemfile (not the gemspec) has
  importmap-rails, turbo-rails, stimulus-rails and tailwindcss-rails; run its installer and
  partitia-ui's in it and commit what they write (exclude `test/dummy/app/components/ruby_ui`
  from RuboCop); ignore `test/dummy/app/assets/builds/*`. Component tests:
  `ApplicationController.new` with an `ActionDispatch::TestRequest`, then
  `controller.view_context.render(component)`; integration tests parse with Nokogiri.
- Phlex traps: a component method named `context` breaks every helper (Phlex's `view_context`
  reads `context`); a block that returns the page as a String must go through `render(block)`
  when something was written before it; `Views::Base` in development writes an HTML comment
  first, so a layout must not inherit it.
- Stubbing a generator's private method in a test: inside `Generator.no_commands { }`, or Thor
  takes the stub for a command.
