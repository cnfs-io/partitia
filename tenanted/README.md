# Partitia::Tenanted

Optional multi-tenancy for Partitia Rails apps (ADR 0003), built on
[activerecord-tenanted](https://github.com/basecamp/activerecord-tenanted):
one SQLite database per tenant.

It provides:

- the **global plane**: a shared database holding the `Partitia::Tenanted::Tenant`
  registry;
- the **tenant plane**: one database per tenant, keyed by the tenant's immutable
  handle, provisioned when a `Tenant` is created, with an `after_provision` hook
  registry that other engines (iam) seed through;
- the reserved **platform** database (handle `platform`): never a tenant, reached
  only through `Partitia::Tenanted.with_platform`;
- request → tenant resolution (subdomain by default; host map and header
  resolvers included);
- the unknown-tenant system page (`/tenant-unknown`) and the apex's no-sign-in 404;
- the platform console's access seam (`Partitia::Tenanted.platform_console_guard`);
- migration status across the global, platform and tenant databases.

Headless (ADR 0008): no screens, layouts or front-end gems. The tenant console
(`/tenants`, screens over `Partitia::Tenanted::Tenant`) is partitia-ui's, mounted
only when the app installs partitia-ui. Without it, tenants are managed from the
console or the services (`Tenant.create!`, `provision_platform!`).

The engine is not isolated: it draws `/tenant-unknown` into the app's routes, and
the app subclasses its controller.

## Install

```ruby
# Gemfile
gem "partitia-tenanted"
```

```bash
bundle install
bin/rails generate partitia:tenanted:install
```

The generator:

- writes `config/database.yml` with a `global` database and a `tenant` database
  (`tenanted: true`) in **every environment**, each taking its migrations from
  the engines (`<%= Partitia::Support.migrations_paths_yaml(:global) %>`,
  `(:tenant)`). It does this only when the file is missing or is still the stock
  file `rails new` wrote (production's Solid cache/queue/cable databases are
  kept). A file that already has the layout is left alone. A customized file
  without it stops the generator before anything is changed, with the layout to
  adopt printed;
- adds `tenanted "tenant"` to `ApplicationRecord` and
  `include Partitia::Tenanted::TenantResolution` to `ApplicationController`;
- sets `config.action_dispatch.tld_length = 0` in development, so
  `acme.localhost` resolves to subdomain `acme`;
- creates `TenantNotFoundController` and `config/initializers/partitia_tenanted.rb`
  if they don't exist;
- runs `db:migrate`, creating the global database;
- prints the entry points and what is left to do.

Every step is guarded: a second run changes nothing and asks nothing.

The `:tenant` (`db/migrate`) and `:global` (`db/global_migrate`) migration scopes
are declared by the engine (`migration_scopes`, partitia-support's engine contract); the app
adds nothing for them. Every tenant database, the platform's included, gets every
`:tenant` migration (host tables too); only `with_platform`'s scope guard keeps code
to the `partitia_iam_` tables there.

### After install

1. Decide who may use the platform console: set
   `Partitia::Tenanted.platform_console_guard` (a callable run as a
   `before_action` in controller context). Unset, `/tenants` answers 403.
2. Provision the reserved platform database, once per environment:
   `Partitia::Tenanted.provision_platform!(owner_email: "you@example.com")`.
3. Create tenants:
   `Partitia::Tenanted::Tenant.create!(name: "Acme", subdomain: "acme", owner_email: "owner@acme.test")`,
   then visit `http://acme.localhost:3000`.

The tenant's database is selected at the Rack layer (activerecord-tenanted's
middleware, given `Partitia::Tenanted.request_handle`: the resolver, then the
`Tenant` lookup to its handle), so mounted engines such as partitia-cognito's
`/auth` run in the tenant's database with no app wiring: a sign-in on
`acme.localhost` lands in acme's database. A blank or unknown subdomain runs
untenanted, and the app's own routes redirect it to `/tenant-unknown`.

With partitia-cognito, a sign-in needs a selected database: the engine adds a
`Partitia::Cognito.before_sign_in` hook, so `/auth/login` (and `/auth/callback`)
on an unknown subdomain redirects to `/tenant-unknown`, and on the apex answers
404 ("Sign in at your workspace's address"), both before the IdP. The apex is
not a sign-in (ADR 0003 §8: apex login asks for the workspace). The platform's
own sign-in is a host entry point that pins the reserved database for the round
trip, as the dummy's `/platform/login` does (`identity.rb`); its root's link
token is `bin/rails partitia:iam:bootstrap TENANT=platform`.

With partitia-support's telemetry (`partitia:support:telemetry`, `rack_tracing` on by default), every request's server
span carries `tenant.subdomain` and `tenant.handle`, set at the Rack layer.

With partitia-iam, each tenant's root principal is seeded on creation with a
bootstrap link token; `bin/rails partitia:iam:bootstrap TENANT=<subdomain>`
issues a fresh one for the first sign-in (partitia-iam's README). The console
guard is still the app's to set; `test/dummy/config/initializers/identity.rb`
in this repo is a reference for it.

## Migrations

Migrations are read in place from the app and every engine (each one's Rails `paths`) through
`Partitia::Support.migrations_paths`; nothing is copied. Tenant-plane tables
live in `db/migrate`, global-plane tables in `db/global_migrate`. Tenant
databases are migrated when provisioned; `bin/rails db:migrate:tenant` (from
activerecord-tenanted) migrates existing ones, `bin/rails db:migrate` the global
database.

Released migrations never change (CI compares them with the last tag). At boot,
partitia-support checks that each database reading a scope's migrations reads all of them.

### Migration status

activerecord-tenanted has no status task for tenant databases, and its tenant
connections raise `PendingMigrationError` when a migration is pending. This one
reads each database through its own temporary connection, so pending migrations
show as `down`:

```bash
bin/rails partitia:tenanted:migrate:status                     # every database
ARTENANT=<handle> bin/rails partitia:tenanted:migrate:status   # one (also global, platform)
```

```
global: storage/development.sqlite3

 Status   Migration ID    Migration Name
--------------------------------------------------
   up     20260601033001  Create partitia tenanted tenants

platform (reserved): storage/development/platform.sqlite3
...

tenant ccjq42tq (acme): storage/development/ccjq42tq.sqlite3

 Status   Migration ID    Migration Name
--------------------------------------------------
   up     20260703120001  Create partitia iam accounts
  down    20260703120002  Create partitia iam principals

3 databases; pending: tenant ccjq42tq (acme) (1)
```

A database whose file doesn't exist yet is listed as `(database not created)`
and is not created.

## System pages

Both pages are plain HTML from i18n (`partitia_tenanted.system.*` in
`config/locales/en.yml`), with no layout and no CSS (`Partitia::Support::SystemPage`).
A client that doesn't ask for HTML gets the message as plain text.

| Page | When | Host view that replaces it | Locals |
|---|---|---|---|
| unknown workspace, 404 | `/tenant-unknown`, where the not-found seam redirects | `app/views/partitia/tenanted/tenant_unknown.html.erb` | `title`, `message`, `link`, `name` |
| no workspace here, 404 | `/auth/login` and `/auth/callback` on the apex (with partitia-cognito) | `app/views/partitia/tenanted/no_workspace.html.erb` | `title`, `message`, `link` |

A host view is rendered with `layout: false`; it can render a layout itself. Change
the strings by overriding the i18n keys in the app's locale files. For more than the
page, override `#unknown` in the host's `TenantNotFoundController`.

## Console (with partitia-dev)

When partitia-dev is loaded, `rails console` gains `switch!("<handle>")` to enter
a tenant's database (`switch!` alone to leave), `Tenant` shortcuts under `t`,
and the current tenant in the prompt.

## Deleting a tenant

Destroying a `Tenant` (the console's Delete) removes its registry row. What happens to
its database file is `on_tenant_destroy` (`config/partitia_tenanted.yml`, or
`PARTITIA_TENANTED_ON_TENANT_DESTROY`):

- `keep` (default): the file stays. `each_tenant`, `db:migrate` and the migration status
  list tenants from the files on disk, so they still include it.
- `archive`: the file (with its `-wal`/`-shm`) moves to `archive/` beside the tenant
  databases, as `<handle>-<UTC time>.sqlite3`; it is no longer a tenant on disk and the
  data is kept (`Partitia::Tenanted.archive_tenant(handle)`).
- `delete`: the file is deleted (activerecord-tenanted's `destroy_tenant`).

```yaml
# config/partitia_tenanted.yml
production:
  on_tenant_destroy: archive
```

## Notes

- `tld_length = 0` is development-only; production resolves subdomains with the
  default `tld_length`.
- Request tracing is partitia-support's telemetry (`rack_tracing`); tenanted only adds
  the tenant attributes to its server span.

## Development

Minitest against the multi-tenant dummy host (`test/dummy`):

```sh
bin/rails test           # or bundle exec rake test; COVERAGE=1 for SimpleCov
bin/rubocop
```

## License

[MIT](https://opensource.org/licenses/MIT).
