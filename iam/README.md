# Partitia::Iam
Identity for partitia apps: accounts, principals (human and machine), credentials,
identity links to an IdP, and the root principal's bootstrap.

Headless (ADR 0008): no screens, layouts or front-end gems. Its public surface is
its models and services (`Resolution`, `Bootstrap`, `RootRecovery`, `TenantSeeder`)
and the `Partitia::Iam::Authenticatable` concern, which the host mixes into its own
controllers; they render in the host's layout. Screens over iam (users, roles) are
partitia-ui's.

## Usage
How to use my plugin.

## Configuration

`Partitia::Iam::Config` (`config/partitia_iam.yml`, `credentials.partitia_iam`,
`PARTITIA_IAM_*`):

- `hmac_key`: the server-side key for access-key secret digests (HMAC-SHA256).
  Unset, it is derived from `secret_key_base`
  (`Rails.application.key_generator.generate_key("partitia_iam/hmac_key", 32)`),
  so there is no extra secret to manage. Production refuses to boot on the old
  public literal `iam-development-hmac-key-not-a-secret`.

  **Rotating `secret_key_base`** changes the derived key, so every stored
  access-key secret digest stops verifying and every machine credential must be
  reissued. If you rotate `secret_key_base`, pin `hmac_key` first: set it in
  `credentials.partitia_iam.hmac_key` or `PARTITIA_IAM_HMAC_KEY`, to the key the app
  uses now (`Partitia::Iam.config.hmac_key` in a console, never printed to a log) or
  to a new key (then reissue the credentials).
- `account_handle`: the account segment of URNs and access-key IDs in a
  single-tenant app. `partitia:iam:install` pins one in
  `config/initializers/partitia_iam.rb`; `PARTITIA_IAM_ACCOUNT_HANDLE` wins over it.
  Unpinned, each process mints its own (so each Puma worker differs, and every boot
  changes it); production refuses to boot without a pin unless partitia-tenanted is
  loaded, where the current tenant's handle is used.
- `allow_unverified_email` (default false): development and test only, for an IdP
  that doesn't verify emails; `:jit` then creates a principal without one. The app
  refuses to boot with it on in any other environment.
- `session_key`, `region`: see `lib/partitia/iam.rb`.

The production checks are `Partitia::Iam::Config`'s (`production_check`, partitia-support's
mechanism): support's railtie runs them after the app's initializers and raises
`Partitia::Support::Config::ProductionError`. They follow
`Partitia::Support.production_boot_checks?`: skipped while `SECRET_KEY_BASE_DUMMY`
is set (`assets:precompile` in Rails' Dockerfile).

## Installation
Add this line to your application's Gemfile:

```ruby
gem "partitia-iam"
```

And then execute:
```bash
$ bundle
```

Or install it yourself as:
```bash
$ gem install iam
```

## Extension point

`Partitia::Iam::Principal` ends with `extension_point` (partitia-support's model extensions,
D9): a host, or an engine such as appwork-chatter, adds to every principal type from one
initializer, add-only, by name:

```ruby
Partitia::Support.extend_model "Partitia::Iam::Principal", with: "Appwork::Chatter::Participant"
```

## Integrations

iam requires neither sibling. Each integration is wired from the other side, or
switched on by `defined?(Partitia::Tenanted)`.

### With partitia-signin

signin verifies the IdP's ID token and hands the assertion to its
`Partitia::Signin.identity_resolver` slot. signin's installer wires that slot,
in `config/initializers/partitia_signin.rb`, to:

```ruby
Partitia::Signin.identity_resolver = ->(assertion, policy, link_token) {
  Partitia::Iam::Resolution.resolve(assertion:, policy:, link_token:)
}
```

`Resolution.resolve` maps `(issuer, subject)` to a principal through
`IdentityLink`, under the policy signin's `policy_resolver` picks for the request:

- `:jit`: a known identity returns its principal; an unknown one gets a new
  `HumanPrincipal` and link on the spot, if the IdP sends an email with
  `email_verified: true`; otherwise it fails with `unverified_email`. With a
  `link_token` it resolves as `:invite_only` does, so root is claimed in a public
  app too, and a bad token fails rather than making a new principal.
- `:invite_only` (signin's default): a known identity returns its principal; an
  unknown one needs a valid `link_token` (passed as `/auth/login?link_token=…`),
  which binds it to the pre-seeded principal and is consumed. Otherwise the
  result fails with `unknown_identity` or `invalid_link_token`.
- Any other policy fails with `invalid_policy`.

On success signin stores `principal.id` under its `session_key`;
`Partitia::Iam::Authenticatable` reads it back as `current_user`. Both default to
`:partitia_iam_user_id`, so change both or neither. Resolution has no tenancy
logic: it runs in whatever database is already selected.

### First sign-in: claiming root

Every database has one root principal (ADR 0004), and signin's policy fails closed
(`:invite_only`): nobody signs in until an identity is linked. The first one is root,
claimed with its bootstrap link token:

```sh
bin/rails partitia:iam:bootstrap                 # single-tenant (OWNER_EMAIL=… for root's email)
bin/rails partitia:iam:bootstrap TENANT=acme     # with partitia-tenanted (TENANT=platform too)
```

It prints `ROOT=unclaimed`, `LINK_TOKEN=<token>` and `LOGIN_URL=<app URL>/auth/login?link_token=<token>`
(signin's mount), or `ROOT=claimed`. The app URL is `URL=http://host:port` when given (the
address the browser uses; `cnfs bootstrap` sets it from `CNFS_HOST`), else
`http://localhost:3000`, or `http://<TENANT>.localhost:3000` with partitia-tenanted
(`TENANT=platform`: no `LOGIN_URL` without `URL`). Sign in once at `LOGIN_URL`: `Resolution` binds the IdP
identity you use to root and consumes the token. From then on root signs in with no
token. Each run while unclaimed issues a new token (single use, 7 days) and the old
one stops working; a database with no root yet (a single-tenant app) is seeded first
with the Account and root, as tenants are. A locked-out root:
`Partitia::Iam::RootRecovery.reset!` in its database. The service behind it is
`Partitia::Iam::Bootstrap`.

### With partitia-tenanted

When partitia-tenanted is loaded, iam's engine appends `TenantSeeder` to
`Partitia::Tenanted.after_provision`. Each provisioning run then seeds, inside the
new database, the `Account` singleton (named for the tenant) and a root
`HumanPrincipal` for the context's `owner_email`, unclaimed and with no link token:
root's first-sign-in token comes from `bin/rails partitia:iam:bootstrap TENANT=<subdomain>`
(`Partitia::Iam::Bootstrap`), redeemed with an `:invite_only` sign-in. This runs for
`Partitia::Tenanted::Tenant.create!` (each tenant database) and for
`Partitia::Tenanted.provision_platform!(owner_email:)` (the reserved platform
database). If seeding raises, provisioning is aborted and the tenant is not created.

Under tenancy the account handle in URNs and access-key IDs is the current
tenant's handle (`Partitia::Iam.current_account_handle`), unless the host pins
`account_handle`. A sign-in on a tenant's subdomain has to run in that tenant's
database, so the tenant must be selected at the Rack layer before signin's
callback; see `tenanted/test/dummy/config/initializers/identity.rb`.

## Seeds

iam's seed schema (`db/seed_schema.yml`, `Partitia::Support::Seeds`) reads a seed set's
`people.yml`, where every person is defined once: a human principal, found by `email` (else
`name`).

```yaml
# people.yml
yann: { name: Yann, email: yann@example.com }
```

With `sign_in: { method: identity_by_email, issuer: <the IdP's issuer> }` in `seed.yml`
(development only: refused in production), each person with an email gets an identity link
`(issuer, subject: email)`, so an IdP whose `sub` is the email signs them in as that person.

## Development

Minitest against the dummy host (`test/dummy`), FactoryBot's factories in `lib/partitia/iam/factories` (shipped: `Partitia::Support.factory_paths`):

```sh
bin/rails test           # or bundle exec rake test; COVERAGE=1 for SimpleCov
bin/rubocop
```

## Contributing
Contribution directions go here.

## License
The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
