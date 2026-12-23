# Architecture

**Status: Agreed (2026-10-22).** `cnfs engine check` (D0) is to enforce the contract below. The
decisions behind it, with the evidence from the earlier apps, are at the end.

Partitia is a family of Rails engines that apps compose. Each engine is a gem in this repo
(`<dir>/partitia-<dir>.gemspec`), developed against a `test/dummy` app, and installed into an
app by its own generator.

## Layers

| Layer | Engines | Job |
|---|---|---|
| Base | support, dev | What every engine and app uses: config, logging, instrumentation, Rails.event context, redaction, the plugin registry, telemetry (the bridge to OpenTelemetry, support D7), console tooling |
| Identity | tenanted, iam, signin | Who is asking and in which tenant: tenancy (optional), principals and authorization, sign-in through an IdP |
| Integration | anfs | The platform the app runs on: anfs's toolkit API (its spaces, docs stores, reports) as models, over anfs-sdk, the client anfs ships (anfs-g61vs). Headless |
| Presentation | ui | partitia's only UI (ADR 0008): Phlex + RubyUI operator screens over the core gems' services, their thin controllers, the default shell. Every other engine is headless |

**Dependencies point down or sideways, never up.** Base never depends on identity. support depends
on no sibling. Within a layer an engine may integrate with another only optionally (below).

```mermaid
graph BT
  support
  dev
  tenanted --> support
  iam --> support
  signin --> support
  ui --> support
  anfs --> support
  ui -. screens over services .-> tenanted
  iam -. optional .-> tenanted
  signin -. host wires .-> iam
```

## The engine contract

An engine meets every rule, or the exception is written here with its reason.

### 1. Naming

- Gem `partitia-<name>`, module `Partitia::<Name>`, require `partitia/<name>`. `Iam`, `Ui`: no
  acronym inflections (they change the host's inflections).
- No top-level constants, with one exception: the Phlex/RubyUI host namespaces `Views`,
  `Components` and `RubyUI`, which those libraries expect at the top of the app (Q4). Tables
  `partitia_<name>_*`; events, spans and log tags
  `partitia_<name>.*`; config `partitia_<name>` (`config/partitia_<name>.yml`,
  `PARTITIA_<NAME>_*`); generators `partitia:<name>:<generator>`; rake `partitia:<name>:*`.

### 2. Dependencies

- Every sibling the code needs at runtime is a gemspec dependency.
- An optional sibling is detected with `defined?(Partitia::<Name>)`, never required, and each
  integration is listed in the engine's README ("With partitia-tenanted: …").
- Cross-engine wiring the engine cannot know goes through a hook the host or the other engine
  fills (`Partitia::Tenanted.after_provision`, `Partitia::Signin.identity_resolver`), never a
  constant reference across engines.

### 3. Registration

- Every engine (a `Rails::Engine`; nothing else may) keeps the engine contract, whether or not
  it has tables or views today (Q6): `include Partitia::Support::Engine` in its engine class.
  The railtie gems (support, dev) have no engine. Support finds the engines by
  walking `Rails::Engine`'s subclasses for the module, and reads each one's Rails `paths`: its
  migrations (`paths["db/migrate"]`, tenanted's `paths["db/global_migrate"]`) reach the app
  (`Partitia::Support.migrations_paths`, per scope), its factories (`paths["factories"]`,
  `lib/<family>/<engine>/factories`, shipped in the gem), its seed schema
  (`paths["db/seed_schema.yml"]`, `Partitia::Support::Seeds`) and seeds (`paths["db/seeds.rb"]`)
  are found the same way. Its views and components reach Tailwind through its own
  `engine.css` (§8). The engine's top-level module is its
  family (Partitia, Appwork), which its log tags and telemetry follow; no family registers
  itself.
- An engine whose topology needs other migration scopes declares them in its engine class
  (tenanted: `migration_scopes tenant: "db/migrate", global: "db/global_migrate"`, replacing
  the default `primary: "db/migrate"`).
- The contract closes after boot: an engine included later raises
  (`Partitia::Support::RegistryFrozen`). `Partitia::Support.reset!` reopens it, for tests.
- An engine with screens adds its menu items to `Partitia::Support.navigation` from an engine
  initializer (§8).
- **Exempt: dev** (Q1). It is console tooling, loaded only by `rails console`: no registration,
  config, install generator, tenancy or services (§3–§6, §9's services; it is in §9's catalog,
  `groups: development test`, no installer). Engines still add their console
  helpers to it (`Partitia::Dev.console`, behind `defined?(Partitia::Dev)`); the earlier apps
  were driven mostly from the console, so helpers like switching tenant are worth the most.

### 4. Configuration

- Settings live in one `Partitia::Support::Config` subclass, `config_name :partitia_<name>` (an
  engine with no settings has none; callables are not settings, see below). Nothing reads ENV
  directly. Values resolve in anyway_config's loader order, each source merged over the one
  before (the last wins):
  1. `attr_config` defaults;
  2. `config/partitia_<name>.yml` (ERB, then the environment's section; `PARTITIA_<NAME>_CONF`
     replaces the path);
  3. `config/partitia_<name>.local.yml`, development only, merged flat (top-level keys, no
     environment sections); gitignored, and where `cnfs services` stores secrets
     (`CNFS_SECRETS_STORE=local`);
  4. credentials (`partitia_<name>:`), then `config/credentials/local.yml.enc` in development
     only;
  5. `PARTITIA_<NAME>_*` (nested keys with `__`).
- anyway_config's optional ejson and doppler loaders, which run after ENV and would override
  it whenever the machine has `ejson` on PATH or `DOPPLER_TOKEN` set, are excluded per class
  (`Partitia::Support::Config.configuration_sources`, anyway_config 2.8); the global registry
  and the app's other config classes are untouched, and a loader the app adds is still read.
- One exception: telemetry steps aside for the standard `OTEL_*` variables when they are set,
  as OpenTelemetry's own convention says.
- Secrets only from credentials or ENV. A development fallback is allowed only when it is
  labelled not-a-secret and production refuses it.
- Endpoints default to the pcm service a developer runs (`stack/telemetry`, `stack/authentik`,
  `stack/glitchtip`), so a generated app works against `pcm up` with no edits. No endpoint, DSN
  or client secret is written into the app as a literal.
- Callables the host must provide (resolvers, guards) are module-level slots that **fail loudly
  or deny** when unset, never silently allow.

### 5. Install generator

- `partitia:<name>:install` exists, even when it has little to do.
- **Idempotent:** a second run changes nothing and asks nothing. Every write is guarded.
- **Never overwrites a host file wholesale** (`force: true` on `template`, `create_file`,
  `copy_file` or `directory`); it injects into it, or stops and says what to change. `force:` on
  `insert_into_file` is fine: it only lets the same line into a file twice. One exception: a file
  that is still exactly what `rails new` wrote may be replaced (tenanted's `database.yml`); the
  line says so with `# §5: stock file only`, and anything else stops with a non-zero exit and
  the change to make.
- Migrations reach the app in place (`migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:scope) %>`
  in `database.yml`, which raises on an unknown scope), not by copying (Q3). At boot support
  checks that every database reading a scope's migrations reads all of them (it fails the boot in
  development and test, and logs in production, or while `PARTITIA_SUPPORT_INSTALLING` is set:
  an app being made, whose installers boot it). A released migration never changes: CI
  compares `db/*migrate/*.rb` with the last tag (`main` before the first). The generator wires **every environment** (development, test, production), and
  every plane the engine has (a global plane is registered by the engine, never by a line in
  the app).
- What a request carries that is secret (OAuth `code` and `state`, tokens) is added to
  `filter_parameter_logging`.
- It ends by printing what the host still has to do, if anything, and the entry points it
  added (paths such as `/auth/login`).
- Migrations are edited in place only before the first release; after it, a change is a new
  migration.

### 6. Tenancy

- Works in a single-tenant app and a multi-tenant one with no code change in the engine.
  Multi-tenant behavior switches on when partitia-tenanted is present.
- Tenant-plane tables in `db/migrate`; global-plane tables in `db/global_migrate` (ADR 0003).
- The reserved platform database is a tenant database (handle `platform`): it gets every
  `:tenant` migration, the host's tables included. Identity only is a rule of use, not of
  schema: `with_platform`'s scope guard raises on any table outside
  `Partitia::Tenanted.platform_table_prefixes` (default `partitia_iam_`). Restricting its
  migrations would need a database config of its own (activerecord-tenanted has one
  `migrations_paths` per tenanted config), which the guard makes unnecessary.

### 7. Observability

- Models and controllers log and instrument through `Partitia::Support::Logging` and
  `Instrumentable` (the support railtie injects them): ActiveSupport::Notifications, for what
  has a duration (spans), named `partitia_<name>.<class>.<verb>`.
- What happens is a `Rails.event` (support D8), named `<engine>.<record>.<verb>`
  (`crm.deal.won`); support sets its context per request and job (tenant, principal, request
  id). Hosts react with `Partitia::Support.on_event`, a job.
- No payload key is in `Partitia::Support::RedactionConfig.sensitive_fields`. Redaction is the
  app's `filter_parameters` plus the family's names, through ParameterFilter (nested values
  too), for params, logs, Rails.event and spans alike.
- Telemetry is support's (`Partitia::Support::Telemetry`, D7, once partitia-telemetry), over the
  OTel API only: Notifications become spans, Rails.event events span events. It owns the app's
  observability settings in one config class: service name, OTLP endpoint and the error
  tracker's DSN (GlitchTip, through `sentry-rails`), each defaulting to the pcm service; the
  app's SDK, exporter and Sentry come from `partitia:support:telemetry`. Without them, one line at
  boot says so (not a silent no-op).
- Spans and dashboards are named for the code, not the app (ADR 0007): the app is
  `service.name`.

### 8. Views (ADR 0008)

- **Core engines are headless:** no screens, no layouts, no front-end gem dependencies (turbo,
  stimulus, importmap, tailwind, jsbundling, cssbundling). Their public surface is their services,
  query objects, middleware and seams. Core is every partitia gem whose dir isn't `ui*`;
  `cnfs engine check` enforces it (§8 headless): no file under `app/views` but `.keep` and
  `app/views/<prefix>/<name>/system/` (the one path for a plain-HTML template a system page may
  need; none needs one today), no such gem in the gemspec. `ui*` gems and appwork's engines ship
  screens (ADR 0008 §3), in Phlex: there the check warns on ERB views.
- **Two exceptions, both plumbing:**
  - protocol flows (signin's `/auth/login`, `/auth/callback`, `/auth/logout`);
  - system pages, rendered through `Partitia::Support::SystemPage`: minimal plain HTML from i18n
    strings, no layout, no CSS, plain text for a non-HTML client. A host view at the page's path
    replaces it (rendered with `layout: false`):

    | Page | Status | Engine | Host view |
    |---|---|---|---|
    | workspace unknown (`/tenant-unknown`) | 404 | tenanted | `partitia/tenanted/tenant_unknown` |
    | no workspace here (`/auth/*` on the apex) | 404 | tenanted (signin's `before_sign_in`) | `partitia/tenanted/no_workspace` |
    | sign-in unavailable (the IdP can't be reached) | 503 | signin | `partitia/signin/sign_in_unavailable` |
- **Screens live in `partitia-ui`:** Phlex classes using RubyUI components, with thin
  controllers calling the core's services, mounted only when the app installs it. Keep logic
  out of components, so a toolkit change touches only the view layer. A screen is
  `app/views/<prefix>/<name>/<resource>/<action>.rb`, class
  `Partitia::Ui::Views::<Resource>::<Action> < Partitia::Ui::View` (the engine pushes that
  directory as the `Views` namespace under its own module); components subclass
  `Partitia::Ui::Component`. An engine with screens (appwork's) depends on partitia-ui and uses
  the same bases.
- **partitia-ui forces no front end** (D9): its gemspec has phlex-rails, ruby_ui (for the
  generator) and tailwind_merge only. The app owns Tailwind (tailwindcss-rails), its JavaScript
  setup, the RubyUI components' source (`app/components/ruby_ui`, copied by RubyUI's generator,
  which `partitia:ui:install` runs) and the token values. A gem's classes reach the app's
  Tailwind through tailwindcss-rails' engines support: `app/assets/tailwind/<engine_name>/engine.css`
  holds the gem's `@source` lines, and the app's `application.css` imports
  `../builds/tailwind/<engine_name>` (the installer adds the line).
- **Navigation:** engines register navigation items in support's registry
  (`Partitia::Support.navigation.add(section, id, context:, label:, path:, icon:, order:,
  visible_if:)`; label an i18n key, path and `visible_if` callables taking the view) from an
  engine initializer, and ship no layouts. A shell reads
  `navigation.items(section, context:, view:)`, filtered and sorted. partitia-ui's shell
  (`Partitia::Ui::Shell`) renders `:main` and `:user` for the context, and the app's layout uses
  or replaces it. partitia-ui's tenant console is the first item (`:main`, `:platform`).
- **The shell** (D9) is the inside of the app's `<body>`: top bar (brand, `:main` items, user
  menu), flash, the page. It depends on no other partitia gem: the context and the user come
  through seams the app sets (`Partitia::Ui.context`, `.current_user`, `.user_label`,
  `.sign_in_path`, `.sign_out_path`; `cnfs new` wires them to iam and signin). The default
  context is `:tenant` on a tenant's subdomain, `:platform` on a multi app's apex, `:default`
  without tenanted. `cnfs new` writes the app's layout as a Phlex class rendering the shell
  (`layout: erb`: Rails' ERB layout rendering it); either way the app owns it.
- **Feature flags:** engines gate through `Partitia::Support.feature?(name, actor:)`, true until
  the app sets `Partitia::Support.feature_resolver` (flipper, typically).
- **Looks:** components use semantic design tokens (CSS variables, shadcn names) whose values
  the app defines. The list is partitia-ui's README's; `partitia:ui:install` writes fudge's
  values (shadcn's neutral theme, light and `.dark`) into the app's CSS once.
- **Engine controllers** inherit the host's `ApplicationController` unless isolation is the
  point (signin's broker), which is then stated.
- **Done (headless cleanup, 2026-10-23):** iam and tenanted carry no views but system pages and
  no front-end gems; tenanted's console is partitia-ui's (`/console/tenants`). D9's first cut
  (2026-10-23): the console is Phlex, the shell and the installer exist, no ERB is left in a
  partitia gem.

### 9. Services and the engine catalog

- The pcm services an app uses in development (authentik, telemetry, glitchtip) are the app's,
  not its engines': its `<name>.yml` lists them (`services:`, which `cnfs new` writes from a
  default per engine: signin's authentik, support's telemetry and glitchtip), and `cnfs up`
  brings them up and binds them (cnfs cli D5). Gems don't know pcm; in production the app's
  config points at real endpoints. The gemspecs carried `partitia.services` until 2026-12-16.
- **The engine catalog** (D6.5): every engine, partitia's and appwork's, describes itself in the
  same metadata, so a recipe names only the engines it asks for and the resolver (`cnfs new`'s
  partitia template, through `~/.config/rails/catalog.rb`) works out the rest. These keys are a
  published contract: `cnfs engine list --json` and the recipe builder read them. Add keys
  freely; renaming or removing one breaks its readers. Values are strings (RubyGems metadata);
  lists are space-separated; a missing key is none (`partitia.tenancy` excepted: without it the
  gem is not in the catalog).

  | Key | Value | Meaning |
  |---|---|---|
  | `partitia.requires` | gem names | Engines this one needs in the app. The resolver adds them (transitively) and bundles and installs them. Covers every `partitia-*`/`appwork-*` runtime dependency in the gemspec (`cnfs engine check` §9); optional integrations (`defined?`, §2) stay out |
  | `partitia.tenancy` | `single`, `multi` or `any` | The apps it fits. `multi`: only in a multi-tenant app (tenanted). A recipe's `tenancy:` (or the one inferred: multi when an engine is `multi`) must fit every engine |
  | `partitia.tables` | `tenant`, `global`, `none` | Where its tables go in a multi-tenant app: `db/migrate` is the tenant plane (every tenant database, the platform's included; the app's primary in a single-tenant app), `db/global_migrate` the global one (§6). `cnfs engine check` compares it with the gem's `db/` |
  | `partitia.provides` | tags | What it gives an app, free-form, for people and the recipe builder. One tag is read: `tenancy` (the engine `tenancy: multi` brings in) |
  | `partitia.install_after` | gem names | Engines whose installer runs before its own when both are in the app (an ordering, not a requirement). support's says `partitia-tenanted` (tenanted's installer rewrites a stock `database.yml`) |
  | `partitia.groups` | Bundler groups | Its Gemfile line's groups (dev: `development test`); none is the default group |
  | `partitia.notes` | one line | What to know before choosing it (a gap, a seam the host must fill) |

  The installer is `<prefix>:<dir>:install` when the gem has
  `lib/generators/<prefix>/<dir>/install/install_generator.rb` (dev has none, Q1). Install order:
  topological, an engine after its `install_after` and after what it requires, unless the
  required engine installs after it (`install_after` wins: tenanted requires support, support
  installs after tenanted); ties keep the recipe's order; a cycle fails `cnfs new` and names it.
  The catalog is every gem-local-linked `partitia-*` and `appwork-*` gem (`cnfs engine list`).
  Today's values: `cnfs engine list`; the reasons: each gemspec's comment and AGENTS.md, "The engine catalog".

### 10. Tests and CI

- Minitest (support D10): `test/dummy`, a host app on SQLite; `test/test_helper.rb` requires
  `rails/test_help`, which keeps the test database on the schema (`maintain_test_schema`); FactoryBot's
  factories in `lib/<family>/<engine>/factories`, shipped so a host's tests and seed sets use them
  (the dummy host's own in `test/factories`). `bin/rails test` and `rake test` run it; `COVERAGE=1` adds SimpleCov.
- RuboCop with rubocop-minitest, the gem's `.rubocop.yml` inheriting the repo's `.rubocop-base.yml`.
- `required_ruby_version` in the gemspec; lockfile platforms `arm64-darwin`,
  `x86_64-linux-gnu`, `aarch64-linux-gnu`.
- An entry in both CI matrices.

## Where each engine stands

Gaps against the contract, from the code on 2026-10-22. These become D3's work list.

| Engine | Gaps |
|---|---|
| support | None (D3 done). A railtie, not an engine, so §3, §6 and §8 don't apply. Telemetry folded in (D7, 2026-12-16): `partitia-telemetry` is retired; its pcm services (`telemetry glitchtip`) are the app's `<name>.yml`'s now (cli D5), as signin's `authentik` |
| dev | Exempt from §3–§6 and §9's services (Q1); in the catalog. Has tests now. No public `Partitia::Dev.reset!` |
| tenanted | None for §8 (headless since 2026-10-23: console in partitia-ui, system pages plain HTML, no tailwindcss-rails). `db:migrate:global` stays in the `db:` namespace on purpose, beside activerecord-tenanted's `db:migrate:tenant`. Migration status also lists activerecord-tenanted's `development-tenant` template database |
| iam | None for §8 (headless since 2026-10-23: no layout, no front-end gems). README's Usage and Installation are still the Rails stub |
| signin | None for §4: production refuses to boot without `issuer` and `client_id` (2026-12-16). |
| anfs | §10: not in CI's matrices until anfs-sdk is on a gem server CI reaches (its Gemfile takes it by path). First cut 2026-12-23: anfs/progress.md |
| ui | None for §8 (D9's first cut, 2026-10-23): the shell, the tenant console in Phlex, `partitia:ui:install` (Phlex, RubyUI, tokens, Tailwind sources). Open: the platform console's own sign-in (its guard is the app's; `cnfs new` opens it in development to local requests), authorization in `visible_if` (S1), cssbundling apps get the `@source` lines to add by hand |

## Wiring an app today

`cnfs new single <name>` or `cnfs new multi <name>` does all of this (D5): the `partitia` template
adds the recipe's engines by gem name and runs the steps below, and the app's `<name>.yml` gets its
`services:`; then `cnfs up` brings up and binds Authentik, telemetry and GlitchTip and serves it,
and `cnfs smoke` checks it. What follows is what the
template does, for reading or for wiring an existing app by hand. Proven on fresh apps
(2026-10-22): each generator run twice, the second changing nothing; both databases migrated.

**Single-tenant** (support, iam, signin): add the gems, then
`partitia:support:install` (the registry line in every environment's primary database),
`partitia:iam:install`, `partitia:signin:install` (mounts
`/auth`, writes `config/partitia_signin.yml`, filters `code`/`state`/`nonce`); `db:prepare`. Each
prints what is left: production secrets, `include Partitia::Iam::Authenticatable` where
sign-in is required; `cnfs up` (or `cnfs services`) registers the Authentik client (public, PKCE). Then
`partitia:support:telemetry` (the OTel SDK, the OTLP exporter, the instrumentation, sentry-rails
and their initializers; a recipe's `telemetry: false` skips it).

**With ui** (both recipes, D9): `tailwindcss-rails` and `tailwindcss:install` first (the app's
Tailwind), the app's layout on the shell, then `partitia:ui:install` with the others (Phlex,
RubyUI and its components, the tokens and partitia-ui's Tailwind sources); the shell's seams
wired to iam and signin in `config/initializers/partitia_ui.rb`; `/me` a Phlex view.

**Multi-tenant** (+ tenanted): `partitia:tenanted:install` **first**, while `database.yml` is
still stock (it writes the global and tenant planes; support's installer then finds them
wired), then the others as above; `db:prepare`; `Partitia::Tenanted.provision_platform!`, then a
`Tenant` per tenant (iam seeds each tenant's account and root on creation). `acme.localhost`
runs in acme's database; an unknown subdomain redirects to `/tenant-unknown`. The tenant
console comes with partitia-ui (`partitia:ui:install`, `/console/tenants`, 403 until
`platform_console_guard` is set; `cnfs new` opens it in development to local requests); without
it tenants are managed from the Rails console or the services. Signing in on a tenant's subdomain needs no
wiring: tenanted selects the tenant's database at the Rack layer, so signin's callback runs
there (D6). Where it selects none there is no sign-in: on an unknown subdomain `/auth/login`
redirects to `/tenant-unknown`, on the apex it is a 404 (tenanted's signin `before_sign_in`
hook); the platform's sign-in is a host entry point (the tenanted dummy's `/platform/login`).
With telemetry (`partitia:support:telemetry`), each request's server span carries `tenant.subdomain` and `tenant.handle`. The first sign-in in any database is root's, with its bootstrap link token
(`bin/rails partitia:iam:bootstrap [TENANT=<subdomain>]`; provisioning seeds root unclaimed,
with no token); the template's `/me` shows who is signed in.

## Decisions (2026-10-22)

The review answered these, checked against the four apps built on the earlier gems (`single`,
`multi`, `factory`, `fudge`).

- **Q1 — dev is exempt** from registration, config, install, tenancy and services. The apps were
  driven mostly from the console (single's log: a dozen web-console sessions; multi's only
  activity: console loads of `Tenant`), so engines keep adding console helpers to it.
- **Q2 — telemetry depends on support** (since D7, 2026-12-16, telemetry *is* support's) and owns the app's observability settings: service
  name, OTLP endpoint, error-tracker DSN. In the apps the OpenTelemetry endpoint came from raw
  `OTEL_*` variables, the GlitchTip DSN was a literal in an initializer, and multi had the gems
  with no initializer, so it silently exported nothing.
- **Q3 — migrations through the registry.** Every app pointed `database.yml` at the engines'
  migration folders and none copied one; engine migrations ran straight from the gems. The gaps
  were that only development was wired, and multi registered the global plane by hand, pointing
  at a folder it did not have.
- **Q4 — `Views`, `Components`, `RubyUI` may be top-level.** fudge, the UI experiment, shows the
  setup that needs them.
- **Q5 — tenanted keeps drawing its routes into the app.** No app exercised it; the multi demo
  (D6) is the test.
- **Q6 — every engine registers**, signin included.
- **Q7 — authorization (Pundit) is later**, when the demo needs it. No app used it.

Also from the apps, now rules above: the OAuth `code` and `state` were in single's log (§5,
filtering); single's log shows guesses at the login path before `/auth/login` (§5, print entry
points); single pinned the URN partition to the old `cnfs` placeholder (ADR 0007).
