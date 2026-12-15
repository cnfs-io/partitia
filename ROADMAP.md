# Roadmap

Partitia is the set of Rails engines every CNFS app builds on: support, dev, telemetry, tenanted,
iam, cognito, ui. Appwork (shared functionality only some apps need) comes later.

**Near-term destination:** `cnfs new single`, choose engines through the recipe, `cnfs server` on
0.0.0.0, and the app works against the pcm services: login through Authentik, traces in Grafana,
errors in GlitchTip. Then the same for `multi` (multi-tenant).

## Decisions

- **Naming:** gems are `partitia-<name>`, modules `Partitia::<Name>` (the `mission_control-jobs`
  pattern). `Partitia::Iam`, never `IAM`: an acronym inflection in an engine changes the host
  app's inflections. No Partitia gem defines a top-level constant (tenanted's `Tenant` and
  `GlobalRecord` move under `Partitia::Tenanted`).
- **Apps are generated, not maintained.** `apps/` holds recipes (`single.yml`, `multi.yml`); the
  apps themselves are throwaway output of `cnfs new`. A hand edit to a generated app means a
  template or generator is missing something.
- **UI (ADR 0008, 2026-10-23; supersedes "Phlex and RubyUI everywhere"):** the core gems are
  headless: no screens, no layouts, no front-end gem dependencies. The exceptions are protocol
  flows (`/auth/*`) and plain, overridable system pages. `partitia-ui` (Phlex + RubyUI), a
  sibling gem in this repo, owns the operator screens, their thin controllers and the default
  shell. The navigation contract (a registry) is in support, the shell in partitia-ui, and the
  layout in the app (`cnfs new`). The cross-layer look is semantic design tokens. appwork follows
  the same strategy and is Phlex-based.
- **Docs:** `doc/` (ADRs, plans 001–012) and the Obsidian notes are a baseline to mine, not to
  bring up to date. New docs start from the code. ADRs 0002–0004 match the code and carry over.
- **Tooling:** `cnfs`, an anfs tool in the cnfs source's `rails` package, is how engines and
  apps are made and run. Generic Rails shell helpers are stack's `rails` package.
- **URNs:** the partition is the app's (`Partitia::Support::UrnConfig`,
  `PARTITIA_URN_PARTITION`, default `partitia`), and `find_by_urn` only resolves this app's,
  service's and account's URNs (ADR 0007). Event and span names stay `partitia_*` in every app;
  apps differ by OpenTelemetry `service.name`.
- **Skills come after the thing they describe is stable**, one per task, not per engine:
  `partitia-engines` (building an engine) after D2–D3, `partitia-apps` (building an app: the
  application builder, onboarding) after D6. Engine-specific knowledge lives in the engine's
  README and install generator. Each destination closes with a short "what an agent needs to
  know" note below, so the skills start from what was learned.

## D0 — Tooling: the `cnfs` CLI

D0 built `cnfs` (formerly `partitia`, alias `pt`).

- [x] `new`, `list`, `server` (0.0.0.0 through `bin/dev`), `log`, `engine new`, `template`,
      `path`/`cd`, `config`; bats suite
- [x] `engine check [gem...]` — the contract's static checks per gem (naming, Ruby, lockfile
      platforms, CI matrix, test schema, no `force: true`, registration, install generator, ERB
      views as a warning until D9); failures and warnings only unless `--all`; exit 1 on failure
- [x] `services` — the pcm services the app's engines declare, up/down (`--down` also takes the
      DSN out of the secrets store)
- [x] `smoke [app]` — the D6 acceptance as a command. Cheap first: `/up` 200, `/auth/login` 302 to
      Authentik, a forced error lands in GlitchTip, a trace in Tempo (curl + `pcm exec`); CHECK
      STATUS DETAIL, exit 1 on failure, about 35 s. `--login` (D6) adds a real headless sign-in
      as Authentik's bootstrap admin (`--host acme.localhost` on a tenant)
- [x] `ci [gem...]` — what CI runs (Ruby and gem matrix from `.github/workflows/ci.yml`), in
      pcm's `ruby-ci` job container via `pcm run`: fresh clone, frozen bundle, rspec, rubocop;
      a GEM STATUS SPECS LINT table, exit 1 on failure. Gems are cached per Ruby, so a warm run
      is about 30 s a gem

## D1 — Ground truth

- [x] Spec baseline: each gem bundled and its suite run, before anything changes
- [x] Rename to `partitia-*` / `Partitia::*`: gemspecs, modules, files, generators, table
      prefixes, config names, instrumentation events
- [x] Declare sibling runtime dependencies in the gemspecs (optional integrations detected
      with `defined?` stay undeclared)
- [x] gem-local: add this repo, `gem-local build`; every gem loads from anywhere
- [x] Specs green against the baseline
- [x] URN partition is the app's, default `partitia`; strict `find_by_urn` (ADR 0007)
- [x] CI: an RSpec job alongside lint, on the same per-gem matrix; both green on Ruby 4.0.7
      (checked in a `ruby:4.0.7` Linux container from a fresh clone, lockfiles frozen)

**What an agent needs to know (D1):**
- Each gem bundles and runs alone: `cd <gem> && bundle exec rspec`; siblings come from Gemfile
  `path: "../<dir>"` entries, and from anywhere else through gem-local.
- A fresh checkout has no test databases. Rails dummies load their schema through
  `ActiveRecord::Migration.maintain_test_schema!` in `spec/rails_helper.rb`; a new engine needs
  the same line.
- Lockfiles carry `arm64-darwin`, `x86_64-linux-gnu` and `aarch64-linux-gnu`; a new gem's
  lockfile needs `bundle lock --add-platform x86_64-linux-gnu aarch64-linux-gnu` or CI cannot
  install its native gems.
- A gemspec without `required_ruby_version` makes RuboCop parse it as Ruby 2.7 and report
  `Lint/Syntax` on modern code.
- CI's Ruby is `RUBY_VERSION` at the top of `.github/workflows/ci.yml`; keep it the Ruby the specs
  were run on.

## D2 — The engine contract

- [x] Drafted from the code: `ARCHITECTURE.md` (layers, contract §1–§10, each engine's gaps,
      today's wiring, questions Q1–Q7); repo `AGENTS.md`; support's `CLAUDE.md` is its `AGENTS.md`
- [x] Reviewed together; Q1–Q7 answered (with the evidence from the earlier apps); Agreed

## D3 — Each engine meets the contract on its own

- [x] In order: support, dev, telemetry, tenanted, iam, cognito; each installed into a fresh app,
      not only its dummy (single- and multi-tenant `rails new` apps: second runs change nothing,
      databases migrate, served on 0.0.0.0)
- [x] dev gets specs (72)
- [x] iam's install generator is wired into the templates (D5)
- [x] Known from the rename: `partitia:tenanted:views` `source_root`; ui's `eager_load!`; tenanted's
      test DB
- [x] The gaps table in `ARCHITECTURE.md`, engine by engine; what is left there is small or
      belongs to D9 (ERB views, ui's installer)
- [x] Small follow-ups from that table: cognito's unreachable IdP is a 503 (was a 500); dev
      loads `pry-byebug` only with the console; iam's README lists its integrations
- [x] tenanted's `trace` setting: removed in D6; telemetry's `rack_tracing` is the one control
- [x] tenanted: migration status for tenant databases: `partitia:tenanted:migrate:status`

**What an agent needs to know (D3):**
- `cnfs engine check` is the contract's static check; run it after touching an engine.
- Prove an engine in a fresh `rails new` app, not only its dummy: install twice (the second run
  must leave `git status` clean), `db:prepare`, `cnfs server`, real requests. Both bugs D3 found
  (support's installer on a tenanted `database.yml`; `*.localhost` never resolving a tenant)
  passed every spec and showed up only there.
- Install order: `partitia:tenanted:install` before anything that edits `database.yml`.
- Parallel agents share the session's scratchpad: give each its own uniquely named directory;
  one agent's `rm -rf fresh` deleted another's app.

## D4 — pcm wiring

- [x] telemetry: OTLP to `stack/telemetry` (`localhost:4318`); the app sets `service.name`
- [x] Grafana dashboards in this repo, provisioned through `GRAFANA_DASHBOARDS_DIR`, querying the
      `partitia_*` span names (the old `cnfs-*` dashboards are gone and queried `cnfs_*`):
      `telemetry/dashboards/`, Partitia / Overview and Partitia / Identity
- [x] request spans: OTel's Rack, ActionPack and ActionView instrumentation, wired by
      telemetry's installer behind `rack_tracing` (default on,
      `PARTITIA_TELEMETRY_RACK_TRACING=false`); the `partitia_*` spans are their children
- [x] errors: `sentry-rails` to `stack/glitchtip`, including `Rails.error.report` (the generated
      `sentry.rb` sets `register_error_subscriber`, off in sentry-rails)
- [x] cognito: `stack/authentik`, with a blueprint that registers the OIDC client (no manual
      wizard). `cnfs services` provisions it and `/auth/login` redirects to it with the client
      (`cnfs smoke`); a real sign-in through it is proven in D6 (`cnfs smoke --login`)
- [x] `cnfs services`: provisions each installed engine's services through pcm's public commands
      only (`pcm provision`/`deprovision`, pcm 0.3.0); never commits a secret.
      - Non-secrets (issuer, client_id) are deterministic for pcm and already written by the
        installers; `cnfs services` checks they agree.
      - Secrets (the DSN; later CLIENT_SECRET) go to a store, `CNFS_SECRETS_STORE`:
        `local` (default): `config/partitia_<engine>.local.yml`, `/config/*.local.yml` gitignored;
        `fnox`: piped to `fnox set` in the app's `fnox.toml` with the space's provider (1Password
        through its service-account token), so fnox exports `PARTITIA_<ENGINE>_*`. Both reach
        the engines through anyway_config with no engine code; `cnfs server` runs under
        `fnox exec` when a `fnox.toml` is present
      - First run points `GRAFANA_DASHBOARDS_DIR` (`~/.config/pcm/env/telemetry.env`) at
        `telemetry/dashboards/` in this repo

How it is built:

- The containers change in stack (pcm-containers skill), modelled on `postgres/provision`:
  authentik gets bootstrap admin/token settings, a blueprints mount, and `provision`/
  `deprovision` hooks that apply an idempotent per-app blueprint and print `ISSUER`, `CLIENT_ID`;
  glitchtip gets hooks that create the org and project and print `DSN`
- Hooks run only through pcm. Before `pcm provision` lands, test them through a scratch local
  pcm definition that lists the service in `x-pcm.depends_on`, never by running the script
- OIDC client type is a setting: `client_type=public|confidential` in the authentik hook and
  in cognito's config. Only `public` (PKCE, no secret) is implemented; `confidential` is
  rejected with "not yet supported", leaving room for the secret to flow through `cnfs services`
  into credentials later

**What an agent needs to know (D4):**
- The loop is `pcm up telemetry` → `cnfs services` → `cnfs server` → `cnfs smoke`. Grafana is
  <http://localhost:8080> (anonymous); Tempo publishes no port: query it through Grafana's
  datasource proxy (`/api/datasources/proxy/uid/tempo/api/search`) or
  `pcm exec -s grafana telemetry -- wget -qO- http://tempo:3200/...`.
- A trace shows in Tempo about 30 s after the request (5 s batch export, then the live-store);
  an empty search right after a request means wait, not broken. `smoke` polls for 120 s.
- Every request is a trace rooted at OTel's server span (`GET /up`, `GET /auth/login`), with
  the `partitia_*` spans as children (`rack_tracing`, default on). With
  `PARTITIA_TELEMETRY_RACK_TRACING=false` only `partitia_*` events become spans and `/up` has
  no trace. `/auth/login` gives `partitia_cognito.sessions_controller.login_start` and the IdP
  discovery call either way; `smoke` takes the newest trace for the service.
- Span attributes are `<event name>.<payload key>`
  (`span.partitia_cognito.sessions_controller.callback.outcome`); the dashboards group by them.
  Tempo 3 serves TraceQL metrics (`| rate()`, `quantile_over_time`) from its live-store with no
  Prometheus or metrics-generator: dashboards cover recent data only (1 h retention).
- Grafana runs TraceQL *search* panels in the browser; `/api/ds/query` answers them with "backend
  TraceQL search queries are not supported". Check metrics panels through `/api/ds/query`,
  search panels through the proxy.
- The forced error is `Rails.error.report` through `bin/rails runner` (one GlitchTip issue,
  "cnfs smoke: a forced error", one event a run). An app made before the `sentry.rb` change lacks
  `register_error_subscriber` and reports nothing that way: add the line, or delete `sentry.rb`
  and re-run `partitia:telemetry:install`.
- GlitchTip's events for an app: `pcm exec -s web glitchtip -- ./manage.py shell -c ...` with
  `IssueEvent.objects.filter(issue__project__organization__slug="partitia",
  issue__project__slug=<slug>)`.
- Container logs: `pcm logs <service> [-s NAME] [-f] [--tail N] [--since T]` (pcm 0.4.0).

Later (longer term):

- [ ] Confidential OIDC clients: the hook generates and prints `CLIENT_SECRET`, `cnfs services`
      stores it in the app's credentials, cognito sends it at the token endpoint

## D5 — Recipes and template

`cnfs new single|multi` produces a wired app with no manual steps. D6 depends on it; the UI does
not (that is D9).

- [x] Engines by gem name through gem-local, not `~/spikes/chorus` paths; no `binding.pry`
- [x] The recipe selects engines: `single` and `multi` recipes (`partitia.yml` / `<app>.yml`)
- [x] `~/.config/rails/templates/cnfs.rb` rewritten as `partitia.rb`: the engines' installers in
      the D3 order (tenanted before anything that edits `database.yml`), then `db:prepare`
- [x] Proven like D3: a fresh `cnfs new single` and `cnfs new multi`, installers re-run with no
      changes, `cnfs services`, `cnfs server`, `cnfs smoke`

**What an agent needs to know (D5):**
- `cnfs new <recipe> <name> [rails new options]`; `cnfs new <name>` alone is a plain `rails new` (plus
  `<name>.yml` beside it, if any). A recipe is `<recipe>.yml` in `CNFS_APPS_HOME`, else the
  shipped `~/.config/rails/recipes/{single,multi}.yml` (cnfs `rails` package). `cnfs` hands it to the
  templates as `CNFS_RECIPE`; `lib.rb` merges it over `partitia.yml`, and `<name>.yml` over it.
- A recipe is the templates' answers: `templates.partitia.engines` (and `tenants` for the demo
  tenants), every `dev` gem answered (a template set to `false` is not applied; the old `ui`
  template the recipes switched off this way is gone since D9).
  Any template gem left without an `install:` answer makes `rails new` stop and ask.
- `templates/partitia.rb` adds `partitia-<engine>` lines to the Gemfile with
  `path: "#{partitia_gems}/partitia-<engine>"`, `partitia_gems` being gem-local's home
  (`RUBY_LOCAL_GEMS_HOME`) read when bundler runs; `Gemfile.lock` still records the absolute path.
  It fails early when an engine is not linked (`gem-local build`). After bundling: the installers
  in D3's order, `db:prepare`, and with tenanted a guarded block in `db/seeds.rb` (platform
  database, then `Tenant` per demo subdomain) and `db:seed`.
- The app records its recipe in `./partitia.yml` (`recipe:` and the engines); `cnfs list`'s RECIPE
  reads it, and `cnfs template apply partitia` re-runs everything from it. That re-run leaving
  `git status` clean is the idempotency check.
- The template adds `/config/*.local.yml` to `.gitignore`, so `cnfs services` (local store) leaves a
  fresh app clean.
- Tenant resolution runs in `ApplicationController`: `/` on a fresh app is Rails' welcome page and
  resolves nothing. Check it with `/tenants`: `acme.localhost` 403 (the console guard, after the
  tenant resolved), an unknown subdomain 302 to `/tenant-unknown`.
- `cnfs engine check` with no gems fails on `ui` (no installer: D9); check the recipe's engines by
  name.

## D6 — The demo

- [x] `single`: `cnfs new single` → `cnfs services` → `cnfs server` → Authentik sign-in, a trace in
      Grafana, an error in GlitchTip; scripted as `cnfs smoke --login` (curl, headless, as akadmin)
- [x] `multi`: tenant from subdomain (`*.localhost`); Authentik accepts every tenant through one
      regex redirect (`redirect_regex=` on the authentik hook, stack authentik 0.3.0;
      `cnfs services` adds `http://[a-z0-9-]+\.localhost:<port>/auth/callback` beside the strict
      apex one), each tenant keeping its own session (host-only cookie) and principals (its own
      database). Production custom domains: later
- [x] First sign-in with the fail-closed default: root claims itself with its bootstrap link token
      (`bin/rails partitia:iam:bootstrap [TENANT=<subdomain>]`); `/me` is the check page
- [ ] **The person signs in via browser** (the checklist below)
- [x] Sign-in on a multi-tenant app's apex or an unknown subdomain (was: to Authentik, then a 500,
      `NoTenantError`). A sign-in needs the database the Rack layer selected; tenanted adds a
      cognito `before_sign_in` hook: an unknown subdomain redirects to `/tenant-unknown`, the
      apex answers 404 ("sign in at your workspace's address"), both before the IdP. The apex
      is not a sign-in (ADR 0003 §8); the platform's sign-in stays a host entry point that pins
      the reserved database (the dummy's `/platform/login`); its root's token is
      `partitia:iam:bootstrap TENANT=platform`
- [x] One control for request tracing: tenanted's `config.partitia_tenanted.trace` and its request
      span are gone; with telemetry's `rack_tracing` the server span carries `tenant.subdomain`
      and `tenant.handle` (set at the Rack layer); Overview's tenant panels query it

**Browser check (the person).** Authentik's admin is `akadmin`; its password is
`AUTHENTIK_BOOTSTRAP_PASSWORD` in `~/.config/pcm/containers/authentik/local.env` if you set it
there, else that variable's default in the authentik definition's `.env.schema`
(`pcm path authentik`). Authentik reads it on its first start only: if you changed the password
in Authentik since, use yours.

1. [ ] `pcm up telemetry`; `cnfs new single demo1 && cnfs services && cnfs server` (port 3000; another
       port: `CNFS_PORT=<port>` for both `cnfs services` and `cnfs server`)
2. [ ] In the app: `bin/rails partitia:iam:bootstrap` prints `ROOT=unclaimed` and
       `LINK_TOKEN=<token>`
3. [ ] Open `http://localhost:3000/auth/login?link_token=<token>`: Authentik's sign-in page;
       sign in as `akadmin`
4. [ ] You land on <http://localhost:3000/me>: "Signed in", the root principal (`owner@demo1.test`,
       `urn:partitia:iam::<account>:user/1 (root)`), database `storage/development.sqlite3`
5. [ ] Sign out (the button), then <http://localhost:3000/me> again: it goes to Authentik and back
       with no token (Authentik remembers you; root is claimed: the task now prints
       `ROOT=claimed`)
6. [ ] Multi: `cnfs new multi demo2 && cnfs services && cnfs server`, then
       `bin/rails partitia:iam:bootstrap TENANT=acme` and
       `http://acme.localhost:3000/auth/login?link_token=<token>`: `/me` on `acme.localhost`,
       root `owner@acme.test`, database `storage/development/<acme's handle>.sqlite3`
7. [ ] Still in demo2: <http://localhost:3000/me> on the apex is not signed in (sessions are per
       host): it sends you to `/auth/login`, a 404 "No workspace here: sign in at your
       workspace's address", with no trip to Authentik; <http://bogus.localhost:3000/me> and
       <http://bogus.localhost:3000/auth/login> go to `/tenant-unknown` ("We couldn't find that
       workspace")

**What an agent needs to know (D6):**
- First sign-in: cognito fails closed (`:invite_only`; its installer no longer sets `:jit`). Each
  database has one root principal; `bin/rails partitia:iam:bootstrap` (iam,
  `Partitia::Iam::Bootstrap`) seeds it where nothing did (a single-tenant app) and, while root
  has no identity link, issues a new single-use link token (stdout `ROOT=`, `LINK_TOKEN=`). The
  first sign-in with `/auth/login?link_token=` binds that IdP identity to root. Each run while
  unclaimed invalidates the previous token. Multi: `TENANT=<subdomain>` (or `platform`); tenants
  are seeded on creation.
- Tenant sign-in needs no app wiring: tenanted selects the database at the Rack layer
  (`Partitia::Tenanted.request_handle` given to activerecord-tenanted's middleware), so cognito's
  mounted callback runs in the tenant's database. The dummy's `identity.rb` only adds the
  platform flag on top.
- Authentik's ID token `iss` ends in `/`; cognito compared it with the slash trimmed and refused
  every real sign-in (its specs used an issuer without one). Now `iss` must equal the configured
  issuer exactly. The live discovery spec (`spec/integration`) passes against pcm's Authentik.
- Headless sign-in: `/auth/login` → Authentik's authorize → `/if/flow/<slug>/?<query>`; drive it
  through `GET/POST /api/v3/flows/executor/<slug>/?query=<that query, encoded>` with one cookie
  jar: `ak-stage-identification` (`uid_field`), `ak-stage-password` (`password`, on stdin), then
  `xak-flow-redirect` back to authorize, which (implicit consent) redirects to the app's
  callback. No CSRF header is needed. `cnfs smoke --login` does exactly this.
- The bootstrap admin's password is in the running container's environment:
  `pcm exec -s server authentik -- printenv AUTHENTIK_BOOTSTRAP_PASSWORD` (into a variable, never
  echoed).
- Authentik `fullmatch`es regex redirect URIs; the hook still stores `^(?:…)$`. A `redirect_uri`
  that matches nothing (another port or host) is a 400 "Redirect URI Error" at authorize.
- `/me` (from the template, app-owned, tiny ERB until D9) is where cognito lands after sign-in
  (`after_sign_in_path`) and after a failed one (`after_failure_path`, the reason in
  `flash[:alert]`, shown as `<p id="alert">`; `cnfs smoke --login` reports it); it shows the
  principal and the database it was read from. The template replaces `/me`'s files only while
  they are a version it wrote, so re-applying is idempotent and keeps an app's edits.
- Remote browser: `CNFS_HOST=<server IP>` for `cnfs services`, `server`, `smoke`, `bootstrap`.
  Authentik derives the issuer from the request's `Host`, so the app's back channel (discovery,
  token, JWKS) must use the browser's host too: off localhost, `cnfs services` writes `issuer:`
  into `config/partitia_cognito.local.yml` (flat; `--down`, or a run on localhost, removes it).
- `curl` 8.x resolves `*.localhost` to loopback by itself; no `--resolve` needed.
- Don't edit the `cnfs` script while a `cnfs` command runs: bash reads the script as it goes
  (a `cnfs new` died after `rails new` finished when the file changed under it).
- Where tenanted selected no database there is no sign-in: cognito's `before_sign_in` hooks
  (tenanted adds one) run before `/auth/login` and `/auth/callback`. Unknown subdomain:
  `/tenant-unknown`; apex: 404. `cnfs smoke` in a multi-tenant app expects that 404 on the apex
  and checks a tenant's redirect with `--host`. The apex stays untenanted on purpose: pinning
  it to the platform database would make the console's `POST /tenants` provision inside
  activerecord-tenanted's shard-swap lock, and the reserved database would answer app queries
  unguarded (ADR 0003 §2).
- Request tracing is one switch, `rack_tracing`. tenanted sets `tenant.subdomain`/`tenant.handle`
  on the current span from `Partitia::Tenanted.request_handle`, which runs inside OTel's Rack
  server span (support's `Instrumentable.set_span_context`: no telemetry dependency). Inside a
  `partitia_*` notification block the current span is that event's span, not the server span.
- Code reloading in development: tenanted re-applies `subtenant_of` to each engine's
  `ApplicationRecord` in `to_prepare`. In `after_initialize` a reload left iam's models on the
  global database and every sign-in callback was a 500 (`Could not find table
  'partitia_iam_identity_links'`) until the server restarted.

Found while drawing DIAGRAMS.md (2026-10-22), small, after the pause:

- [x] ARCHITECTURE §4: the real anyway_config order includes `config/<name>.local.yml` (dev,
      flat; `cnfs services` relies on it) and `config/credentials/local.yml.enc`; the ejson and
      doppler loaders would override ENV when present: decide whether `Partitia::Support::Config`
      disables them. Done (2026-10-23): documented; excluded per class
      (`configuration_sources`, anyway_config ~> 2.8), the global registry untouched
- [x] ARCHITECTURE §6 says the platform database holds identity only, but it gets every tenant
      migration (host tables too); only `with_platform`'s scope guard limits it. Fix the doc or
      the migrations. Done: the doc (one tenanted config has one `migrations_paths`; restricting
      would need a platform database config of its own, and the guard already enforces it)
- [x] tenanted's Engine body replaces support's `migrations_paths_for` at load time (a multi app
      has no `:primary` scope); works only because it runs at `Bundler.require`. Make it an
      explicit registration. Done: `Partitia::Support.register_migration_scopes`, which collects
      again when called after support's initializer
- [x] The provisioning-time bootstrap token is only in memory (`TenantSeeder.last_bootstrap_token`,
      racy), so the first sign-in always needs `partitia:iam:bootstrap`: drop it or persist it.
      Done: dropped; the seeder seeds root unclaimed with no token
- [x] Stale comments: tenanted `install.rake` (a hard-coded `db/global_migrate` line), iam's engine
      (`[:primary]`; it is `[:tenant]` in a multi app)

Remote access (2026-10-23): a browser on another machine than the one serving the app got
redirected to `localhost` (the issuer and the registered callback both say localhost). Workaround
today: `ssh -N -L 3000:localhost:3000 -L 9000:localhost:9000 -L 8080:localhost:8080 -L
8000:localhost:8000 <server>`, then use localhost in the remote browser (`*.localhost` too).

- [x] `CNFS_HOST` (default `localhost`): `cnfs services` registers
      `http://$CNFS_HOST:<port><mount>/callback` and the issuer `http://$CNFS_HOST:9000/…` (the
      authentik hook takes a `host=` setting instead of hard-coding localhost in ISSUER; stack),
      the app gets the issuer from `config/partitia_cognito.local.yml`; `cnfs server` and
      `cnfs smoke` use the same host. Proven 2026-10-23: a fresh single app with
      `CNFS_HOST=172.31.16.185`, `cnfs smoke --login` signed in with app and Authentik both on the
      IP (the identity link's `iss` is the IP issuer)
- [x] `partitia:iam:bootstrap` prints `LOGIN_URL=<app URL><mount>/login?link_token=…` while root
      is unclaimed (`URL=` env, else `http://localhost:3000` or `http://<tenant>.localhost:3000`);
      `cnfs bootstrap [app] [--tenant T] [--url U]` runs it with `URL` from `CNFS_HOST`/`CNFS_PORT`
- [x] A failed sign-in shows its reason: cognito's `after_failure_path` (default
      `after_sign_out_path`); the template sets it to `/me`, whose tiny ERB renders
      `flash[:alert]`/`flash[:notice]` (and "Not signed in" instead of bouncing to the IdP when
      there is an alert). Real screens are partitia-ui's (D9)
- [ ] Multi-tenant over an IP: wildcard DNS for tenant subdomains (`acme.<ip>.sslip.io`, or a
      dnsmasq wildcard from pdt's `dnsmasq` pcm container); check tenanted's subdomain resolver
      against it. Today `cnfs services` registers no tenant callback regex unless `CNFS_HOST` is
      `localhost` (it says so in the row), and `cnfs bootstrap --tenant` refuses an IP host

Headless core (ADR 0008), small, after the pause:

- [x] iam drops turbo-rails, stimulus-rails, importmap-rails, tailwindcss-rails and its layout;
      tenanted drops tailwindcss-rails
- [x] tenanted's tenant console (views and controllers) moves to partitia-ui; until D9 it stays
      as is behind partitia-ui's mount, or is console- and service-only. Decided: as is (ERB),
      `Partitia::Ui::TenantsController` at `/console/tenants` (`partitia:ui:install` stub mounts
      `/console`), drawn only with partitia-tenanted; the guard stays tenanted's
- [x] System pages (`tenant-unknown`, sign-in unavailable, apex 404) are plain HTML from i18n,
      overridable by the host at the same view path (`Partitia::Support::SystemPage`; paths in
      ARCHITECTURE §8)
- [x] support: the navigation registry (sections per context; items with label, path, icon,
      order, `visible_if`); engines register in their initializers. partitia-ui's tenant console
      is the first item
- [x] `cnfs engine check`: the headless rule (no views, layouts or front-end dependencies outside
      `ui` gems; protocol flows and system pages exempt); replaces the ERB-views warning for core
      gems (§8 headless); `ui*` gems and appwork's engines keep the ERB-until-D9 warning

## Pause — the person reviews

After D6: the person reviews and pushes every repo (the first CI run on the new layout), then
tests by hand. Nothing starts until they say.

## D6.5 — Apps layer: testbed, showcase, recipe builder

The third layer beside partitia (plumbing) and appwork (business engines): applications composed
from both. Two repos, under `~/spaces/cnfs/apps/` (GitHub `cnfs-io/testbed`, `cnfs-io/showcase`):

- **testbed**: persisted, regenerable apps (what `cnfs new` makes today, kept instead of thrown
  away). A recipe per app (`single`, `multi`, `kitchen-sink` with every engine, product-shaped
  ones like LGAT and RWS), the generated app committed so regenerating after a template or
  installer change shows its diff, CI per recipe (`cnfs new`, `engine check`, `cnfs services`,
  `cnfs smoke`) against partitia and appwork at the commits under test. appwork's fresh-app proof
  happens here. Its ROADMAP holds flipper and app-level concerns.
- **showcase**: polished apps that market partitia and appwork to the world. Content after D9.

- [ ] testbed repo: README, AGENTS.md, ROADMAP, `recipes/`, `single` and `multi` generated by
      `cnfs new` (made fresh, not carried over from the old `apps/`)
- [ ] showcase repo: README and ROADMAP only
- [x] `cnfs new` finds recipes in the testbed (a recipes path setting) as well as the shipped ones:
      `CNFS_RECIPES_PATH` (colon-separated, looked in first), then `CNFS_APPS_HOME`, then the
      shipped ones; this machine's points at `~/spaces/cnfs/apps/testbed/recipes`
- [x] Engine catalog: gemspec metadata beside `partitia.services` (`partitia.requires`,
      `.tenancy` single|multi|any, `.tables`, `.provides`, `.install_after`, `.groups`,
      `.notes`; ARCHITECTURE §9) in every partitia and appwork gem; `cnfs engine list` lists it
      across both through gem-local (ENGINE STATUS first, `--json`); `cnfs engine check` §9
      checks it against the gemspec's dependencies and `db/`
- [x] Resolver: a recipe names what was asked for; requirements (transitively), tenancy and the
      install order come from the catalog (`~/.config/rails/catalog.rb`; replaces `partitia.rb`'s
      `partitia_known_engines` and the D3 order); appwork engines in recipes. single and multi
      regenerate identically to the old template (only `credentials.yml.enc`, random per app,
      differs)
- [x] `kitchen-sink` in the testbed: multi-tenant, every partitia and appwork engine; appwork's
      fresh-app proof (installers clean and idempotent, smoke `--login` on acme)
- [ ] Recipe builder: an agent skill over a non-interactive `cnfs recipe new`: describe the app,
      get a recipe from the catalog with a reason per engine, confirm, `cnfs new`
- [ ] Feature flags seam: `Partitia::Support.feature?(name, actor:)`, true unless the app wires
      flipper (actors are URNs); appwork engines gate through it; flipper itself is proven in
      the testbed. The seam is in support (2026-10-23: `feature_resolver`, actors with
      `flipper_id` or URN strings); appwork and the testbed are what's left

**What an agent needs to know (D6.5):**
- A recipe is `templates.partitia.engines` (short names, `okf`, or gem names, `appwork-okf`),
  optionally `tenancy: single|multi`, and `tenants`. Name only what the app asks for; the
  catalog adds requirements and prints them (`added  partitia-support (required by …)`). Try a
  recipe without an app: `ruby ~/.config/rails/catalog.rb resolve [--tenancy multi] <engine>...`
  (JSON: engines with reasons, install order, installers).
- The catalog is the gemspecs of gem-local's links (`partitia-*`, `appwork-*`): a gemspec change
  is live at once, a new gem after `gem-local build`. `cnfs engine list` shows it; STATUS
  `invalid` says why in NOTES. A gem with no `partitia.tenancy` is not in it.
- Install order: an engine after its `install_after` and after what it requires, unless the
  required one installs after it (tenanted requires support; support installs after tenanted,
  which rewrites a stock `database.yml`). Ties keep the recipe's order. Don't make requires imply
  order everywhere: that is the cycle the first draft hit.
- `requires` is for gems the app must bundle and install (it covers the gemspec's
  `partitia-*`/`appwork-*` dependencies; `cnfs engine check` §9 says when it doesn't). Optional
  integrations (`defined?`) stay out; cognito → iam is `install_after` plus a note.
- `tenancy`: only tenanted is `multi`. `tenancy: multi` in a recipe brings the engine that
  `provides` `tenancy`; `single` with a multi-only engine fails before anything is written.
- appwork's tables are tenant-plane (`db/migrate`): in a multi app they are in every tenant
  database (and the platform's schema); the global database holds only the tenant registry.
- A fresh app that bundles partitia-ui needs its host autoload roots guarded (fixed: a missing
  `app/components` stopped `rails new` at `importmap:install`). gtd requires partitia-ui, so any
  recipe with gtd gets `/console` mounted.
- Proving the resolver didn't change an app: generate with the old template too (a scratch
  `XDG_CONFIG_HOME` whose `rails/` is `git archive HEAD` of the templates, every other entry a
  symlink to `~/.config`) and diff tracked files; diffing against the committed testbed apps
  also shows every earlier template change.
- `cnfs engine check` with no gems now passes on ui (its installer is a stub); the D5 note
  above is history.

## D7 — Production deploy (to scope)

anfs is building generic infrastructure tooling (EC2, a local Proxmox VM, containers, later
k3s), which cnfs will use the way it uses pcm today. partitia's side: what an app needs from it
(filed to anfs as requirements input, r-20261022-7).

Not designed yet. The choices that touch the engines: the production database (tenanted on
SQLite, or Postgres), the deploy target (Kamal, or RWS), and the secrets path (fnox and
1Password through the space, credentials).

Before an app goes to production:
- [ ] **Turbo link prefetch.** Turbo 8 GETs a link when the mouse rests on it (~100ms), so
      sweeping across links runs those pages' queries: on appwork-crm's dashboard tiles, 100+
      queries with no click (seen 2026-12-15). Decide per host: off app-wide
      (`<meta name="turbo-prefetch" content="false">` in the layout), or on, with
      `data-turbo-prefetch="false"` on links to heavy pages (dashboard tiles, the pipeline
      board). The engines can set the attribute without JavaScript (ADR 0008); the partitia-ui
      installer could add the meta tag commented out, so each app chooses.

## D8 — appwork up to the partitia names

The ~45 files across chatter, chorus, gtd, micro_manager and okf still on the old names (see
"Outside this repo"), brought onto the partitia engines and contract.

## Services — the plumbing apps still build themselves

Gaps in "common functionality for free" (2026-10-22), most important first. Scheduled after the
pause; each becomes an engine or a feature of an existing one under the contract. Where a pcm
service is needed, the container is built in stack (pcm-containers skill), and only missing pcm
capabilities go to anfs as `anfs report` feature requests.

- [ ] **S1 Authorization:** roles and permissions beyond root (iam has a sign-in gate only):
      a policy model per account/tenant, checked in controllers and views, with URNs as subjects
      and resources
- [ ] **S2 Invitations and email:** invite a user to an account or tenant (invite_only is the
      default and the bootstrap link is the only way in today); a mailer setup and a dev mail
      catcher (pcm Mailpit, `cnfs services`)
- [ ] **S3 Background jobs:** ActiveJob/Solid Queue with the tenant carried into the job (runs
      in the tenant's database) and the trace linked to the request that enqueued it
- [ ] **S4 Audit log:** who did what to which URN, from the `partitia_*` event stream; per
      tenant, queryable
- [ ] **S5 API access:** per-tenant tokens for machine clients (service accounts), scopes, rate
      limiting
- [ ] **S6 Logs and metrics:** structured logs with trace_id/span_id, request metrics; Loki (and
      maybe Prometheus/Mimir) in pcm's telemetry stack, with Grafana datasources
- [ ] **S7 File storage per tenant:** ActiveStorage with tenant-separated keys; an S3-compatible
      pcm service (e.g. Garage or MinIO)
- [ ] **S8 Tenant data lifecycle:** export, deletion (GDPR) and backup per tenant (one database
      per tenant makes this cheap)
- [ ] **S9 The anfs event bus (wait for anfs agents/05):** a gem that plugs apps into the anfs
      bus. The bus carries strict CloudEvents 1.0 and is live on this host: a per-space JSONL
      spool, shipped by anfsd into NATS + JetStream on 127.0.0.1:47222.
      - Outbound: an ActiveSupport::Notifications subscriber; compare Rails 8.1's structured
        `Rails.event` first. It forwards an allow-list of domain events, never the firehose, e.g.
        `filed.report.partitia` → `io.cnfs.partitia.report.filed`, with the payload reduced to
        allow-listed keys.
      - Sink in dev: append to the spool `~/.local/state/anfs/events/<space-id>/YYYY-MM.jsonl`,
        one event per line, under 4 KB, as a single append. In prod: NATS (or Postgres).
      - Inbound: a consumer process subscribes on NATS and turns events into jobs (with S3).
      - Design: `~/spaces/anfs-dev/docs/AGENT-NATIVE.md` ("Plugging in"). agents/05 will define
        the profile, the `io.cnfs.*` namespace and conformance examples to build against; until
        then the profile is in anfs-dev's `units/agents/01-events/plan.md`. Don't build before
        agents/05 lands. S4 (audit) can feed from the same allow-list.

Left to apps: billing; feature flags through flipper (appwork ROADMAP).

## D9 — partitia-ui: Phlex and RubyUI (ADR 0008)

Last, on purpose: it carries the long-term toolkit commitment. Starts with a spike: the tenant
console in partitia-ui, rendered inside an ERB host and a Phlex host, before more screens are
built. The visual baseline: fudge's shadcn tokens as they are (decided 2026-10-23, the person's
default).

- [x] Spike: the tenant console in partitia-ui, its thin controllers over tenanted's services,
      inside the default shell, in an ERB host and a Phlex host (2026-10-23: the testbed's
      `multi`, a Phlex layout; a scratch app with `layout: erb`; screenshots in the testbed's
      `docs/screenshots/wave3-*`). Yak shaving left: below
- [x] `partitia:ui:install`: the Phlex/RubyUI setup (fudge's `phlex.rb`, RubyUI's `ruby_ui.rb`,
      `Components::Base`/`Views::Base`), RubyUI's components through its generator, the token
      list (semantic CSS variables, shadcn names, fudge's values, partitia-ui's README), the
      Tailwind sources for partitia-ui (tailwindcss-rails' engines support), the shell's seams
      initializer; idempotent, prints what is left
- [x] The default shell: top bar, navigation and user menu from support's registry, flash,
      content slot; per context (`:default`, `:tenant`, `:platform`); seams for the user and
      the context (`Partitia::Ui.current_user`, `.sign_in_path`, `.sign_out_path`, `.context`,
      `.user_label`)
- [x] `cnfs new` generates the app's layout on the shell (the testbed's `single` and `multi`
      regenerated; `/me` a Phlex view in it, its three states; the old `ui` template retired)
- [ ] The platform console's sign-in: `cnfs new` opens the console's guard in development to
      local requests; a real app needs the platform's entry point (the tenanted dummy's
      `/platform/login`) and a guard on a platform principal, then the shell's user menu on the
      apex
- [x] kitchen-sink regenerated on the shell (testbed ROADMAP), and appwork's chatter in Phlex
      (wave 4, 2026-10-23: the testbed's `chat` app, a browser sign-in, Messages, live delivery to
      a second session, `smoke --login`; appwork ROADMAP). chorus, gtd, manager, okf's screens left
- [ ] `stylesheet_link_tag :app` (the generated layout) also links
      `app/assets/builds/tailwind/<engine>.css`, tailwindcss-rails' engine entry files, whose
      `@import` of an absolute gem path the browser requests and gets a 404 for (one per engine,
      every page). Harmless (the compiled `tailwind.css` has the classes) but noisy: link
      `"tailwind"` explicitly, or keep the builds dir out of `:app`
- [ ] Later, as partitia's services land: screens for users and roles (S1), invitations (S2),
      audit (S4), API tokens (S5)
- [ ] Later, for support and ui: fudge's `TableDefinition` (declarative columns, param allowlist,
      search and facets) and `Components::DataTable` (RubyUI DataTable, pagy), both marked there
      for "eventual home" in the gems
- [ ] When D9 has taken what it needs from `apps/` (single, multi, factory, fudge: the apps built on
      the earlier gems, broken since the move), the person removes it. D9's first cut took
      fudge's Phlex initializers, base classes and tokens; `TableDefinition`/`DataTable` remain

Decisions (2026-10-23, the first cut):

- **The shell's API:** `Partitia::Ui::Shell.new(brand:, home:, context:)` renders the inside of
  `<body>`; parts are methods a subclass overrides (`brand`, `top_bar`, `main_nav`,
  `user_menu`, `flash_messages`, `content`). It reads the registry (`:main`, `:user`) and five
  seams, each a callable given the view, so it depends on no other partitia gem. A `user_menu`
  registry section was not enough for the user: signing out is a DELETE and the label comes
  from a principal, so those are seams; the `:user` section holds links only.
- **The context seam:** `Partitia::Ui.context`, default `:tenant` when activerecord-tenanted
  has a current tenant other than the reserved platform one, `:platform` on a multi app's
  apex (and the platform database), `:default` without tenanted. It reads
  `ApplicationRecord.current_tenant`, as tenanted itself does; tenanted has no public "context"
  API, and none is added until a second reader needs one.
- **The generated layout is Phlex** (`app/views/layouts/application.rb`,
  `Views::Layouts::Application < Phlex::HTML` with `Phlex::Rails::Layout`; the controller's
  `layout -> { Views::Layouts::Application }`): the app's views and partitia-ui's are Phlex,
  so the layout is one language with them, and the brand and head are plain Ruby. It
  subclasses `Phlex::HTML`, not `Views::Base`, whose development comment would come before the
  doctype (quirks mode). ERB stays a recipe option (`layout: erb`: the shell rendered in
  Rails' stock layout), which is the ERB-host proof.
- **RubyUI's component sources are the app's** (`app/components/ruby_ui/<name>/`), copied by
  RubyUI's own generator through `partitia:ui:install` (only the missing ones), as RubyUI
  intends: the app owns its look. partitia-ui ships none; it defines the top-level `RubyUI`
  kit module so its classes load before the installer has run.
- **The old `templates/ui.rb` and `_ui_plugin.rb` are retired** (deleted from the cnfs
  source): they added phlex-rails, a `~/spikes` ruby_ui path and Hotwire/Tailwind wiring to any
  app or engine, which ADR 0008 moved into partitia-ui and the app. `ui: false` in recipes is
  gone; `ui` is an engine in `templates.partitia.engines`.
- **No JavaScript:** the components partitia-ui uses need no Stimulus; its forms are plain
  forms (token, `_method`), so Turbo Drive works (422 on a failed save) and so does no Turbo;
  sign-in and sign-out carry `data-turbo="false"` (they leave for the IdP).
- **cognito says "signed out"** (`flash[:notice]`); `cnfs new` lands sign-out on `/me`, whose
  third state shows it.

**What an agent needs to know (D9 first cut):**
- An engine with screens (wave 4: appwork's chatter) depends on `partitia-ui` (gemspec and
  `partitia.requires`) and follows partitia-ui's README, "Building screens":
  - views: `app/views/<prefix>/<name>/<resource>/<action>.rb`, class
    `<Module>::Views::<Resource>::<Action> < Partitia::Ui::View`; define `module Views` under the
    engine's module in `lib/` and push the directory in the engine:
    `initializer("<prefix>_<name>.views") { Rails.autoloaders.main.push_dir(root.join("app/views/<prefix>/<name>"), namespace: <Module>::Views) }`;
  - components: `app/components/<prefix>/<name>/*.rb`, `< Partitia::Ui::Component` (Phlex, the
    host's RubyUI kit: `Button(...)`, `Card(...)`; routes, flash, `t`, `form_for_action`);
  - controllers inherit `::ApplicationController` (the host's layout, hence the shell) and
    `render <Module>::Views::...new(...)` with plain values; no logic in components;
  - navigation: `Partitia::Support.navigation.add(:main, :<id>, context: %i[default tenant],
    label: "<prefix>_<name>.navigation.<id>", path: ->(view) { view.<engine route proxy>.<x>_path },
    icon: "<name Partitia::Ui::Icon knows, or add one>", order: <n>)` in an engine initializer;
  - Tailwind: `app/assets/tailwind/<engine_name>/engine.css` with
    `@source "../../../components/<prefix>/<name>"; @source "../../../views/<prefix>/<name>";`
    (relative to that file; `engine_name` is what `isolate_namespace` makes, e.g.
    `appwork_chatter`), and the engine's installer adds `@import "../builds/tailwind/<engine_name>";`
    to the app's `app/assets/tailwind/application.css` after `@import "tailwindcss";` (copy
    `tailwind_sources` from partitia-ui's installer). tailwindcss-rails writes the builds file on
    every build and watch; it is gitignored (absolute path);
  - tokens: style only with the semantic classes (`bg-primary`, `text-muted-foreground`,
    `border-border`, `bg-destructive`...); never raw colours, never a token block of your own;
  - RubyUI components beyond partitia-ui's eight (Alert, Badge, Button, Card, Input, Link,
    Table, Typography): the engine's installer runs `ruby_ui:component <Name>` for the missing
    ones, as `generate_ruby_ui_components` does (it writes into `Rails.root`). One with
    Stimulus (DropdownMenu, Dialog) brings JS into the app's `app/javascript/controllers/ruby_ui`:
    say so in the installer's output;
  - Turbo: the app has it (Rails 8.1, importmap); forms answer 422 on failure and redirect with
    303 after PATCH/DELETE; anything that leaves for another origin gets `data-turbo="false"`.
- The dummy of an engine with screens is a host: its Gemfile (not the gemspec) has
  importmap-rails, turbo-rails, stimulus-rails and tailwindcss-rails; run its installer and
  partitia-ui's in it and commit what they write (exclude `spec/dummy/app/components/ruby_ui`
  from RuboCop); ignore `spec/dummy/app/assets/builds/*`. Render specs:
  `ApplicationController.new` with an `ActionDispatch::TestRequest`, then
  `controller.view_context.render(component)`; request specs parse with Nokogiri.
- Phlex traps met here: a component method named `context` breaks every helper (Phlex's
  `view_context` reads `context`); a block that returns the page as a String must go through
  `render(block)` when something was written before it (Phlex outputs a block's return only
  when the block wrote nothing); `Views::Base` in development writes an HTML comment first, so a
  layout must not inherit it.
- `cnfs smoke --login` reads `/me` as Phlex writes it: one line, `id` first
  (`<dd id="principal" class=...>`, any element with `id="alert"`); keep those ids.
- The generated app: `app/views/layouts/application.rb` and `/me` are written once and kept
  when edited (stock-only replacement, as in D6); `config/initializers/partitia_ui.rb` gets a
  marked block wiring the seams; multi's `partitia_tenanted.rb` a marked dev-only console guard.
  `Procfile.dev` runs `tailwindcss:watch[always]`: `cnfs server` (bin/dev, foreman) often has no
  TTY, and the watcher would exit and take the server with it.
- `cnfs engine check` warns on ERB views in a ui gem or an appwork engine (screens are Phlex);
  partitia has none left.
- From wave 4 (chatter):
  - a component and a model of the same engine share a namespace (`app/components/<prefix>/<name>`
    and `app/models/<prefix>/<name>` are both `<Module>::*`): name components apart
    (`MessageItem`, not `Message`);
  - a Turbo Stream broadcast renders a component directly:
    `Turbo::StreamsChannel.broadcast_append_to(record, target:, renderable: Component.new(...), layout: false)`
    (synchronous; a `_later` job cannot serialize a component), and the page subscribes with
    `include Phlex::Rails::Helpers::TurboStreamFrom` (guard on
    `view_context.respond_to?(:turbo_stream_from)` when turbo-rails is the host's);
  - `cnfs new` with iam includes `Partitia::Iam::Authenticatable` in the app's
    `ApplicationController` (after `TenantResolution`), so engines' controllers inheriting it
    and the shell know the principal on every page;
  - a recipe can seed demo data (`seeds: <file>.rb` beside it; the testbed's `chat`);
  - stubbing a generator's private method in a spec: inside `described_class.no_commands { }`.

## KIV

Kept in view, not scheduled:

- [ ] `db_tracing`: an opt-in telemetry setting for ActiveRecord spans (off by default; one span
      per query is noisy)

## Outside this repo

- [x] appwork (D8): gems renamed `appwork-<name>` / `Appwork::<Name>` (chatter, chorus, gtd,
      manager, okf) on partitia's names and contract; specs and RuboCop green (gtd's 8 board
      examples pending partitia-ui boards); see appwork's ROADMAP
- [ ] For appwork, in this repo: `Partitia::Support.component_tag` tags events by the first
      namespace segment, so appwork's are `partitia_appwork.*`, not `appwork_<name>.*`
- [x] For appwork, in the cnfs CLI: `cnfs engine check` takes the gem prefix from each gem dir's
      `<dir>/<prefix>-<dir>.gemspec` (was hard-wired to `partitia-`), so it runs on appwork too
- [ ] For appwork, in the cnfs CLI: `cnfs ci` can't bundle a repo whose gems come from gem-local
      (ruby-ci mounts only the repo)
- [ ] Gem distribution: generated apps' and appwork's lockfiles record this machine's gem-local
      path, so CI bundles unfrozen. Decide at the pause: publish to a gem server (pcm gemstash),
      git sources, or keep paths
- [ ] **Manual test (the person):** `CNFS_SECRETS_STORE=fnox cnfs services` against the real
      1Password vault through the space's service-account token. Only `fnox set --dry-run` and
      local providers have been tested; check the DSN lands in the vault, fnox exports
      `PARTITIA_TELEMETRY_ERROR_DSN` in the app dir, and `cnfs server` picks it up
- [ ] **What partitia needs from `anfs space setup` / `wsm setup`** (upcoming in anfs; filed as
      input, anfs r-20261022-4). For a space whose apps use `CNFS_SECRETS_STORE=fnox`:
      - a `fnox.toml` at the space root defining a 1Password provider authenticated by the
        space's service-account token (`OP_SERVICE_ACCOUNT_TOKEN`), with a known provider
        name `cnfs` can target (`CNFS_FNOX_PROVIDER`) and a vault per space
      - app dirs below it inherit that provider: an app's own `fnox.toml` (written by
        `fnox set` from `cnfs services`) holds only its keys
      - fnox's shell activation on cd, so `bin/rails c`, runners and jobs see the secrets, not
        only `cnfs server` (which wraps `fnox exec`)
      - non-interactive operation: with the token set, no 1Password unlock prompt, so agents
        can work in the space
