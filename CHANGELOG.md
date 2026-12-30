# Changelog

partitia's gems are released in lockstep: one version (the root `VERSION`) for
partitia-support, -dev, -tenanted, -iam, -signin and -ui, each pinning its siblings to
it exactly. `cnfs release` moves Unreleased under the new version, tags `vX.Y.Z` and
pushes the gems to the private gem server.

## Unreleased

- partitia-iam, breaking: `:jit` creates a principal only for an email the IdP says is verified
  (`email_verified: true`), else fails with `unverified_email`. `allow_unverified_email` turns the
  check off in development and test; any other environment refuses to boot with it on.
- partitia-iam: under `:jit` a link token claims its principal, as under `:invite_only`, so root can
  be claimed in a public app; a bad token fails.
- partitia-dev: `partitia:dev:scratch` refuses a multi-tenant app (what ran "on the scratch copy"
  wrote to its real databases), and `partitia:dev:reset` works in one (it failed after removing the
  registry).
- partitia-anfs, new: anfs's records in a Rails app (`Partitia::Anfs`), a thin adapter over
  anfs-model, anfs's ActiveModel models of its toolkit API (`Anfs::Space`, `Anfs::Item`, ...:
  where, find, create, save, destroy, errors, stale edits; anfs-sbfx0): the models given the app's
  client (one per process, `config/partitia_anfs.yml`, `partitia:anfs:install`), the write grant
  checked before a write leaves, a span per call (`partitia_anfs.<noun>.<verb>`), a `Rails.event`
  per write (`anfs.<noun>.<past>`), the models' errors as HTTP statuses;
  `Partitia::Anfs::TestHelper` for hosts' tests. Needs anfs-sdk and anfs-model ~> 0.52.0.dev (on
  no gem server yet: by path). Its dummy is the testbed's anfs-console: pages over anfs's records.
- partitia-anfs: a write's `Rails.event` masks the sensitive settings among its `KEY=VALUE` params
  too (`assignment: ["DB_PASSWORD=..."]`), by the app's `filter_parameters` and the family's names;
  and a read of a tool the SDK does not know (opened by its own package) is a read, by
  `rpc.discover`'s `x-anfs-grant`: under the read grant it was refused as a write.
- partitia-anfs: `SDK.grant_of` says what is a write of the methods the SDK knows (a read given its
  write-if param, `pcm.container.logs` with `follow`, now is one), and `rpc.discover` is asked for one
  method, not the whole document; a write's event masks the params anfs marks `x-anfs-sensitive`, for
  a tool the SDK does not know. A host's test that stubs `"rpc.discover"` in a table keys it by its
  params now (`Partitia::Anfs::TestHelper`). Needs anfs-sdk at 4504678 or later.
- partitia-anfs: anfs-model's own gateway (`Anfs::Model::Gateway`) works over the engine's: it had
  no `call_raw`.
- partitia-support: `partitia:support:telemetry` bundles outside its own process's bundle: a gem with
  no built version for the app's Ruby (google-protobuf on 4.1) failed to build.

## 0.2.0 (2026-12-18)

- partitia-cognito is renamed partitia-signin (it is the OIDC sign-in broker, not an IdP):
  `Partitia::Signin`, the `signin/` directory, `partitia:signin:install`,
  `config/partitia_signin.yml` (and `.local.yml`), `PARTITIA_SIGNIN_*`,
  `credentials.partitia_signin`, the `partitia_signin` route name and the `partitia_signin.*`
  events and spans. No alias for the old names. The mount path (`/auth`) and the session key
  (`:partitia_iam_user_id`) are unchanged.

## 0.1.1 (2026-12-16)

- support: the boot check of `database.yml`'s migrations_paths logs instead of raising while
  `PARTITIA_SUPPORT_INSTALLING` is set, so a fresh app's installers (which boot it) run; cnfs
  new's template sets it until they have wired `database.yml`. With 0.1.0 `cnfs new` could not
  make an app.

## 0.1.0 (2026-12-16)

- First release of the family: partitia-support (config, the migration and plugin
  registries, navigation, the actor seam, Recorded and Announced, seed sets, telemetry),
  partitia-dev (the console and the engine generator), partitia-tenanted (a database per
  tenant on activerecord-tenanted ~> 0.9.0), partitia-iam, partitia-cognito (OIDC sign-in)
  and partitia-ui (Phlex and RubyUI screens, the tenant console).
- Rails `~> 8.1, >= 8.1.4` (8.1.4.1's security fixes), Ruby `>= 3.4`.
- tenanted: an IP's sslip.io or nip.io name is the apex, so `acme.172-31-16-185.sslip.io`
  is tenant acme.
- cognito and ui: `protect_from_forgery with: :exception`, explicit.
