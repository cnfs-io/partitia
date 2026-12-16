# Partitia::Support

The lean foundation gem for the CNFS family — the `active_support` analogue. It
provides the dependency-light primitives every other CNFS gem and every host app
can depend on freely, in any environment: tagged per-component logging,
notification-based instrumentation, a config base, the family redaction surface,
an engine migration-path registry, the navigation registry, the feature-flag
seam and the system-page renderer.

`partitia-support` carries **no runtime dependency on Rails or OpenTelemetry**. The
primitives are usable pre-boot, before Rails loads; where a feature can use Rails
or OTel when present, it probes for them at runtime and degrades gracefully when
they're absent.

## Installation

```ruby
# Gemfile
gem "partitia-support"
```

```bash
bundle install
```

Requires Ruby >= 3.2.

## Automatic wiring in a Rails app

When Rails is present, the gem's railtie mixes the primitives in for you on boot,
so you rarely include them by hand:

- every `ApplicationRecord` (host app **and** every registered engine) gets
  `logger` **and** `instrument`;
- every `ApplicationController` gets `logger` (not `instrument` — Rails and OTel
  already trace controller actions).

```ruby
class Widget < ApplicationRecord
  def rebuild
    logger.info { "rebuilding #{id}" }             # logger — injected
    instrument(:rebuild, widget_id: id) do |payload|  # instrument — injected
      payload[:parts] = assemble.size
    end
  end
end
```

In a **non-Rails or pre-boot** context, or in a plain Ruby object, include the
mixin you want explicitly — that's the same API the railtie applies:

```ruby
class Report
  include Partitia::Support::Logging
  include Partitia::Support::Instrumentable
end
```

## Logging

Tagged, per-component logging with independent per-tag verbosity over a
host-swappable backend. Each including class gets a logger tagged with its gem's
name, derived from the first namespace segment (partitia-prefixed; for a
`Partitia::<Name>` constant the engine segment is used, so `Partitia::Iam::Credential`
logs under `partitia_iam`):

```ruby
module Okf
  class Button
    include Partitia::Support::Logging   # (auto-injected on ApplicationRecord in Rails)

    def render
      logger.debug { "rendering #{self.class}" }
    end
  end
end
```

`Okf::Button` logs under the tag `partitia_okf`. Use the block form
(`logger.debug { ... }`) for anything expensive — the block is skipped entirely
when the tag's level is disabled.

The tagged logger answers as a Logger, so code that takes `logger` for one (Rails'
own, a gem's) works on every model and controller: `add`/`log` are tagged and
filtered like the level methods, `level` is the stricter of the tag's floor and the
backend's (`level =` sets the tag's floor, never the shared backend's), and the rest
(`silence`, `tagged`, `formatter`, `<<`, ...) goes to the backend.

### Configuring it (host app)

Set the backend and per-tag levels once, in an initializer:

```ruby
Partitia::Support::Logging.backend = Rails.logger            # any Logger-like object
Partitia::Support::Logging.levels[:default] = :warn          # floor for all tags
Partitia::Support::Logging.levels["partitia_okf"] = :debug       # louder for one gem
Partitia::Support::Logging.levels["partitia_tenanted"] = :info
```

If no backend is set and Rails is absent, logging falls back to a plain `$stdout`
`Logger`, so the mixin works unchanged in non-Rails and pre-boot contexts.

`backend` accepts **any Logger-like object** — anything responding to the
standard `debug`/`info`/`warn`/`error`/`fatal` API (e.g. Semantic Logger, Ougai,
or a stdlib `Logger`). Because level filtering lives in the mixin (per tag), set
the chosen backend's own level permissively and let `Partitia::Support::Logging.levels`
do the per-gem gating so the two don't fight.

To mirror each log line onto the currently-active trace span as a span event,
opt in with `Partitia::Support::Logging.bridge_to_spans = true` — a no-op unless the
host also runs `partitia-telemetry` and an OTel SDK.

## Instrumentation

`Instrumentable` emits standardized `ActiveSupport::Notifications` events with no
telemetry coupling. You never hand-type an event name; it's composed from the
class and the verb you pass:

```ruby
module Partitia::Okf
  class Bundle
    include Partitia::Support::Instrumentable   # (auto-injected on ApplicationRecord in Rails)

    def create_concepts
      instrument(:create, bundle_id: id) do |payload|
        created = concept_paths.map { |p| concepts.find_or_create_by(path: p.to_s) }
        payload[:concept_count] = created.size
        created
      end
    end
  end
end
```

The event name follows one convention across the family —
`<component>.<class>.<verb>`, here `partitia_okf.bundle.create`. The `<component>`
half is the **same** identifier `Logging` tags with, so a gem's logs and traces
line up by construction.

These are cheap no-op notifications until something subscribes. If the host
installs `partitia-telemetry`, it subscribes to the `<component>` prefix and turns
each event into a span whose tracer name is that same `<component>`.

## The engine contract

Every engine of the family, partitia's and any other's (appwork's), includes
`Partitia::Support::Engine` in its engine class:

```ruby
class Engine < ::Rails::Engine
  isolate_namespace MyFamily::Billing
  include Partitia::Support::Engine
end
```

That is the whole registration. Support finds the engines by walking `Rails::Engine`'s
subclasses for the module, and reads what it needs from each one's Rails `paths`: its
migrations (`paths["db/migrate"]`), factories (`paths["test/factories"]`) and seeds
(`paths["db/seeds.rb"]`). The engine's top-level module is its family (`MyFamily`): its
constants log and instrument as `my_family_billing`. Including the module in anything but a
`Rails::Engine` raises; so does including it after boot, when support closes the contract.

### Migrations, in place

Migrations run from their engines; nothing is copied into the app. `database.yml` reads
them through ERB:

```yaml
# config/database.yml
primary:
  adapter: sqlite3
  database: storage/primary.sqlite3
  migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:primary) %>
```

`bin/rails g partitia:support:install` adds that line to the primary database of
development, test and production (the flat block, or `primary:` in a multi-database
block), after its `database:` line, and moves the old `migrations_paths[:primary]` form to it.
It is safe to re-run, and where it can't tell where the line goes it changes nothing there
and prints what to add.

`migrations_paths_yaml` raises on a scope no engine declares (a nil `migrations_paths` would
make Rails fall back to `db/migrate` and drop every engine's migrations). After boot,
support checks that each database reading a scope's migrations reads all of them, and that a
database named after a scope that sets none has nothing an engine adds: development and test
fail to boot, production logs it.

By default there is one scope, `:primary`, each engine's `paths["db/migrate"]`. An engine
whose topology needs others declares them in its engine class; partitia-tenanted declares a
multi-tenant app's two:

```ruby
paths.add "db/global_migrate"
migration_scopes tenant: "db/migrate", global: "db/global_migrate"
```

Declared scopes replace the default (a multi-tenant app has no `:primary`). Two engines
declaring the same scope with different folders raise.

A released migration never changes: CI hashes `db/*migrate/*.rb` against the last tag (`main`
before the first) and fails on an edited or deleted one (`Partitia::Support::ReleasedMigrations`).

| Call | Returns |
|------|---------|
| `Partitia::Support.engines` | the engines that include the module, by name |
| `Partitia::Support.each_engine` | the host (`Rails`) and then each engine |
| `Partitia::Support.component_namespaces` | the families: Partitia and every engine's top-level module |
| `Partitia::Support.migration_scopes` | scope → paths key in effect (frozen) |
| `Partitia::Support.migrations_paths` | scope → absolute folders; an unknown scope raises |
| `Partitia::Support.migrations_paths_yaml(scope)` | that scope's folders as YAML, for `database.yml` |
| `Partitia::Support.factory_paths(*engines)` | the engines' factory folders, for FactoryBot |
| `Partitia::Support.seed_files(*engines)` | the engines' seeds files |
| `Partitia::Support.freeze!` / `reset!` | closes the contract (the railtie, after boot) / reopens it and resets logging, extensions and navigation (tests) |

## Navigation registry

The navigation contract (ADR 0008 §4), data only: engines add menu items, a shell
(partitia-ui's, or the app's layout) reads them. Nothing here renders.

```ruby
# in an engine: initializer "partitia_ui.navigation" do ... end
Partitia::Support.navigation.add(
  :main, :tenants,                          # section, item id (unique per section)
  context: :platform,                       # :tenant, :platform, :default, or an array
  label: "partitia_ui.navigation.tenants",  # an i18n key, translated by the shell
  path: ->(view) { view.partitia_ui.tenants_path },  # a String or a callable taking the view
  icon: "building",                         # a name the shell maps to an icon
  order: 10,                                # ascending; ties sort by id
  visible_if: ->(view) { view.current_user&.platform_admin? }  # optional
)

# in the shell
Partitia::Support.navigation.items(:main, context: :platform, view: self).each do |item|
  link_to t(item.label), item.path_for(self)
end
```

- **Sections** are the places a shell draws (`:main`, `:user`, `:console`, `:settings`);
  **contexts** say where it is drawn: `:tenant` (a tenant's app), `:platform` (the
  platform console), `:default` (the apex, or an app without tenancy).
- `items` returns the section's items for the context, sorted; with `view:` only those
  whose `visible_if` passes for it. `visible_if` is where authorization plugs in.
- Adding an id again replaces the item, so a code reload never duplicates it.
  `remove(section, id)` and `clear` exist for apps and specs.

It stays small on purpose: many engines depend on it. It grows (badges, breadcrumbs)
when a real screen needs it.

## Feature flags

One seam engines gate through; the app decides how:

```ruby
Partitia::Support.feature?(:new_billing, actor: current_user)  # => true or false
```

It is `true` for every feature until the app sets a resolver, typically flipper:

```ruby
# config/initializers/flipper.rb
Partitia::Support.feature_resolver = ->(name, actor) { Flipper.enabled?(name, actor) }
```

- The name reaches the resolver as a Symbol; the answer is always a boolean.
- An actor is `nil`, anything responding to `flipper_id`, or a URN string
  (`"urn:partitia:iam::acme:principal/42"`). A URN string reaches the resolver wrapped
  in an object whose `flipper_id` is the URN, so the resolver can hand any actor to
  flipper as it is. Anything else raises `ArgumentError`.
- partitia-support carries no flipper dependency; the app adds flipper and the line
  above.

## System pages

The pages plumbing answers itself (ADR 0008 §1: "workspace unknown", "sign-in
unavailable", the apex 404) render through one controller mixin: minimal plain HTML
from strings the engine takes from i18n, with no layout and no CSS framework.

```ruby
class TenantNotFoundController < ApplicationController
  include Partitia::Support::SystemPage

  def unknown
    render_system_page "partitia/tenanted/tenant_unknown", status: :not_found,
                       title: t(".title"), message: t(".message"), name: @name
  end
end
```

The host overrides a page by placing its own view at the same path
(`app/views/partitia/tenanted/tenant_unknown.html.erb`): it is rendered with
`layout: false` and gets the locals `title`, `message`, `link` and whatever else the
page passes. A non-HTML client gets the message as plain text.

## Rate limits

Named limits over Rails' `rate_limit` (Rails 7.2+), for any endpoint. An engine
registers a limit's defaults, the app overrides them, a controller applies one by name:

```ruby
# an engine, at load (partitia-cognito registers :sign_in, 20 per 60 s)
Partitia::Support::RateLimit.register(:sign_in, to: 20, within: 60)

# a controller
class SessionsController < ApplicationController
  include Partitia::Support::RateLimiting
  partitia_rate_limit :sign_in, only: %i[new callback]
end
```

```yaml
# config/partitia_rate_limits.yml (or PARTITIA_RATE_LIMITS_LIMITS__SIGN_IN__TO=10)
production:
  limits:
    sign_in: { to: 10, within: 60 }
```

- `to` requests per client IP in `within` seconds. An app may define a limit no
  engine registered, with both keys.
- An unknown name raises `Partitia::Support::RateLimit::UnknownLimit` when the
  controller class loads. Values are read then too.
- `only:`/`except:` pass through to `rate_limit`.
- Over the limit: a `<component>.<controller>.rate_limited` notification (payload
  `limit`, `to`, `within`, `controller`, `action`), then the system page
  `partitia/support/rate_limited` with 429 (override it as above; i18n
  `partitia_support.rate_limited.title`/`.message`).
- Counts live in the controller's cache store (`config.action_controller.cache_store`,
  else `config.cache_store`). A `:null_store` never limits, and a `:memory_store`
  counts per process, so each Puma worker allows the full limit: production wants a
  shared store (Solid Cache, Redis, Memcached). In production the railtie logs a
  warning at boot when the store is either of those, saying limits won't hold.

## Extending an engine's models (host apps)

How a host app adds to an engine's models without reopening them (support D9). Three parts:
the engine declares a point, the host registers an add-only module for it, and the host
reacts to the engine's events through jobs.

**The engine** ends each model a host may extend with `extension_point` (a class macro on
every `ActiveRecord::Base`; it runs the load hook `:<full_name_underscored>`, e.g.
`:appwork_crm_contact`). It must be the last statement, after the model's own associations
and scopes. List the points and the events in the engine's README: both are public API.

```ruby
class Contact < ApplicationRecord
  has_many :deals, dependent: :nullify
  extension_point
end
```

**The host** lists every extension in one initializer, by name: engine models can't be
referenced from an initializer, and names are resolved afresh after every code reload.

```ruby
# config/initializers/extensions.rb
Partitia::Support.extend_model "Appwork::Crm::Contact", with: "Lgat::Crm::ContactExtension"
Partitia::Support.on_event "crm.deal.won", job: "Lgat::Crm::EnrollFromDealJob"
```

```ruby
# app/models/lgat/crm/contact_extension.rb (autoloaded, reloadable)
module Lgat::Crm::ContactExtension
  extend ActiveSupport::Concern

  included do
    has_many :enrollments, class_name: "Lgat::Enrollment", foreign_key: :contact_id,
             dependent: :restrict_with_error
    scope :enrolled, -> { where(id: Lgat::Enrollment.select(:contact_id)) }
    before_save { self.lgat_referral_source = lgat_referral_source&.strip } # in-transaction only
  end

  def enrolled? = enrollments.exists?
end
```

- **Add-only.** A module whose instance or class methods, scopes or associations would
  replace the model's raises `Partitia::Support::Extensions::Conflict` when it is included,
  in every environment (production too, at boot). Callbacks and validations add. Column
  readers aren't checked (that would need the database at boot): prefix host columns. To
  change what the engine does, ask it for a callable slot.
- **Resolved at boot.** After the app initializes, and after every reload, every
  registration is resolved: an unknown model, module or `on_event` job, or a model without
  an `extension_point`, raises `Partitia::Support::Extensions::Error`. Registration closes
  after boot.
- **Reload-safe.** The model's last line runs its hook again when it reloads, and the
  module is included into the new class.
- **Events to jobs.** `on_event` subscribes to `Rails.event` and enqueues the job for each
  event of that name, with the payload's keys and `event_context:` (the event's context):
  `def perform(deal_id:, **)`. The job is built while the event is reported, so a job that
  carries the tenant (activerecord-tenanted's) carries the reporter's. Delivery is at most
  once, in process: do the work in the job, never in a subscriber (Rails.event reports, but
  doesn't raise, a subscriber's error in production). Payload and context values must be
  job arguments.
- **Columns** a host adds to an engine table: a migration in the host's `db/migrate`,
  add-only, prefixed (`lgat_`), nullable or defaulted. Engine screens show them through
  partitia-ui's host fields (`Partitia::Ui.host_fields`).
- Never: `class_eval`/`prepend` on an engine model, reopening its class, subclassing it,
  per-tenant extensions.

## Production boot checks

`Partitia::Support.production_boot_checks?` is the one rule for whether a gem's
production boot checks run (iam's HMAC key and account handle, cognito's issuer and
client_id, the rate-limit store warning): true when `Rails.env` is production,
false while `SECRET_KEY_BASE_DUMMY` is set. Rails' Dockerfile sets that for
`assets:precompile`, which boots production without the real credentials or ENV, so
the checks would fail the image build.

## Configuration

`Partitia::Support::Config` is the config base every CNFS gem's config surface derives
from (an `anyway_config` subclass). A gem defines one subclass per surface. Secrets
resolve through the chain below — never inline them in source; use
`rails credentials:edit` or the ENV var. See the `config` skill for the full
convention.

```ruby
module Partitia::Iam
  class Config < Partitia::Support::Config
    config_name :partitia_iam                      # config/partitia_iam.yml, credentials.partitia_iam, ENV["PARTITIA_IAM_*"]
    attr_config :issuer, session_ttl: 3600
  end
end

Partitia::Iam::Config.issuer        # singleton delegation — no explicit instantiation
```

Values resolve in anyway_config's loader order, each source deep-merged over the one
before (the last wins):

1. `attr_config` defaults;
2. `config/<name>.yml`: ERB, then the current environment's section (`<NAME>_CONF=path`
   replaces the path);
3. `config/<name>.local.yml`, in development only (`Anyway::Settings.use_local_files`),
   merged as it is: keys are top-level, not per environment. Gitignored; `cnfs services`
   writes secrets there (`CNFS_SECRETS_STORE=local`);
4. with Rails: `credentials[:<name>]`, then `config/credentials/local.yml.enc` in
   development only;
5. ENV `<NAME>_*` (nested keys with `__`).

anyway_config's optional **ejson** (an `ejson` binary on PATH) and **doppler**
(`DOPPLER_TOKEN` set) loaders are **not read**: they come after ENV, so they would
override it depending on what the machine has installed. `Partitia::Support::Config`
excludes them per class (`configuration_sources`, anyway_config 2.8), which leaves
anyway_config's global registry, and other config classes in the app, alone. A loader
the app registers itself is still read. A class can pick its own list with
`self.configuration_sources = [:yml, :env]`.

### Redaction surface

`Partitia::Support::RedactionConfig` is the single source of truth for field names that
must never be logged or attached as span attributes. It ships `DEFAULT_FIELDS`
(identity, contact, session, and token names) and is extended by **merge** — a
host or gem adds names without re-listing the defaults:

```ruby
# config/partitia_redaction.yml → additional_fields: [ssn, date_of_birth]
# or ENV["PARTITIA_REDACTION_ADDITIONAL_FIELDS"] = "ssn,date_of_birth"

Partitia::Support::RedactionConfig.sensitive_fields        # DEFAULT_FIELDS ∪ additional_fields
Partitia::Support::RedactionConfig.sensitive_field?(:email) # => true
```

This gem **publishes** the list; the enrichment/redaction guards that consume it
live in `partitia-telemetry`.

## Development

Run the tests from the gem root — Minitest, no dummy app (the primitives are
unit-testable without Rails, and the suite exercises the degrade paths directly):

```bash
bundle exec rake test
```

## License

Available as open source under the terms of the
[MIT License](https://opensource.org/licenses/MIT).
