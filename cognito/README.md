# partitia-cognito

`Partitia::Cognito`: the OIDC sign-in broker. An isolated engine that runs the
authorization-code flow (PKCE, RS256-pinned ID-token verification) against a
registry of providers (Authentik first), and hands the verified assertion to a
host-wired `identity_resolver` (partitia-iam's `Resolution`, ADR 0004). It stores
no identities and owns no tables. Its controllers are isolated from the host's
`ApplicationController` on purpose: the broker must run before the host has a
principal.

In development it talks to pcm's `authentik`; the app's `<name>.yml` lists it (`services:`,
which `cnfs new` writes and `cnfs up` brings up and binds; cnfs cli D5).

## Install

```ruby
gem "partitia-cognito"
```

```sh
bin/rails generate partitia:cognito:install            # --mount-path /auth --app-slug <slug>
pcm up authentik                                       # http://localhost:9000
```

The generator is idempotent (a second run changes nothing and asks nothing):

| Writes | When |
|---|---|
| `mount Partitia::Cognito::Engine => "/auth"` in `config/routes.rb` | not already mounted |
| `config/initializers/partitia_cognito.rb`: provider, `identity_resolver` (the policy stays the fail-closed `:invite_only`; JIT is a commented opt-in) | absent |
| `config/partitia_cognito.yml`: issuer, client_id, scopes per environment | absent |
| `:code, :state` in `config/initializers/filter_parameter_logging.rb` | not already filtered (file created if missing) |

## Entry points

Under the mount (default `/auth`):

| Route | |
|---|---|
| `GET /auth/login` | start sign-in (optional `link_token` for invites) |
| `GET /auth/callback` | the OIDC redirect URI to register in the IdP |
| `DELETE /auth/logout` | sign out |

## Configuration

`Partitia::Cognito::Config` (`config_name :partitia_cognito`): `issuer`,
`client_id`, `client_secret`, `scopes` (default `openid email profile`), each from
`config/partitia_cognito.yml`, then `credentials.partitia_cognito`, then
`PARTITIA_COGNITO_*`. Production refuses to boot without `issuer` and `client_id`
(anyway_config `required`, loaded by the engine at boot), except during
`assets:precompile` (`SECRET_KEY_BASE_DUMMY`, `Partitia::Support.production_boot_checks?`).

Also, in seconds: `open_timeout` (3) and `read_timeout` (5) on every call to the
IdP; `discovery_ttl` and `jwks_ttl` (3600 each), how long the discovery document
and the JWKS stay in `Rails.cache`, keyed by issuer and shared by every process. A
token signed with an unknown `kid` refetches the JWKS at once. With a `:null_store`
both are fetched on every use.

The generated yml points development at pcm's Authentik, with the app name as
the Authentik application slug and client ID:

```yaml
development:
  issuer: http://localhost:9000/application/o/<app-slug>/
  client_id: <app-slug>
  scopes: [openid, email, profile]
test:        # stubs; tests use WebMock
  issuer: http://authentik.test/application/o/<app-slug>/
  client_id: test-client-id
production:  # issuer and client_id from PARTITIA_COGNITO_* or credentials
```

`client_secret` is a secret: `bin/rails credentials:edit` (`partitia_cognito:
client_secret:`) or `PARTITIA_COGNITO_CLIENT_SECRET`. Never in the yml.

In Authentik, create an OAuth2/OpenID provider (confidential client, RS256 signing
key, scopes openid/email/profile) and an application with slug `<app-slug>`;
client ID `<app-slug>`; redirect URI `http://localhost:3000/auth/callback`.

Module slots (callables, not config): `identity_resolver` and `provider` raise
`ConfigurationError` when unset; `policy_resolver` defaults to `:invite_only`;
`session_key`, `after_sign_in_path`, `after_sign_out_path`, `after_failure_path`
(where a failed sign-in lands with the reason in `flash[:alert]`; default
`after_sign_out_path`); `before_sign_in`, a
list of callables run in the controller before `/auth/login` and `/auth/callback`
(one that redirects or renders stops the sign-in before the IdP; empty by default).

When the IdP can't be reached (connection refused, timeout, DNS, TLS, a non-200
discovery or JWKS response), `/auth/login` and `/auth/callback` answer **503** with a
plain "identity provider can't be reached" page (text for non-HTML clients), log a
warning with the issuer host, and record `outcome: "idp_unavailable"`. Token
verification failures still redirect with a flash. The page is a system page (ADR
0008): plain HTML from i18n (`partitia_cognito.sessions.unavailable_title`,
`.unavailable`), no layout. The host replaces it with
`app/views/partitia/cognito/sign_in_unavailable.html.erb`, rendered with
`layout: false` and the locals `title` and `message`.

`/auth/login` and `/auth/callback` share partitia-support's named rate limit
`:sign_in` (`partitia_rate_limit`, partitia-support's README): 20 per client IP per
minute by default, overridden in `config/partitia_rate_limits.yml`
(`limits: { sign_in: { to:, within: } }`). Past it they answer the 429 system page
`partitia/support/rate_limited`.

One sign-in is two requests, so the default lets one IP sign in about 10 times a
minute. Users behind one shared IP (a school's NAT, an office) reach that at once:
an app for them raises the limit. The IdP guards passwords; this limit only has to
stop floods.

```yaml
# config/partitia_rate_limits.yml: a school building's class signing in at 8:00
production:
  limits:
    sign_in: { to: 300, within: 60 }
```

## With partitia-iam

The generated initializer wires `identity_resolver` to
`Partitia::Iam::Resolution.resolve` (resolved lazily; neither gem requires the
other). `session_key` must match iam's (both default `:partitia_iam_user_id`).

The first sign-in is root's, with its bootstrap link token
(`bin/rails partitia:iam:bootstrap` prints it; sign in once at
`/auth/login?link_token=<it>`): see partitia-iam's README, "First sign-in".

## With partitia-tenanted

The callback has to run in the tenant's database. partitia-tenanted selects it at
the Rack layer (`Partitia::Tenanted.request_handle`), before the mount, so a
sign-in on `acme.localhost` lands in acme's database with no app wiring. Authentik
must accept each tenant's callback: `cnfs services` registers a regex redirect URI
(`http://[a-z0-9-]+\.localhost:<port>/auth/callback`) beside the apex one.

Where tenanted selected no database there is nothing to sign in to: tenanted adds a
`before_sign_in` hook, so `/auth/login` on an unknown subdomain redirects to
`/tenant-unknown` and on the apex answers 404, both before the IdP.

## Development

```sh
bin/test                 # IdP stubbed with WebMock; no network, no container
bin/rubocop
```

The live discovery test runs against pcm's Authentik and is skipped otherwise:

```sh
pcm up authentik
AUTHENTIK_ISSUER=http://localhost:9000/application/o/<slug>/ bin/test test/integration/authentik_test.rb
```

The dummy (`test/dummy`, DB-less) mounts the engine at `/auth`.

## License

MIT.
