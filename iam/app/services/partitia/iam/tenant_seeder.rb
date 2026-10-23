module Partitia
  module Iam
    # Seeds identity into a freshly provisioned database. Registered into
    # Partitia::Tenanted.after_provision (guarded) by the engine, and run INSIDE the new
    # database's tenant context (Plan 001's contract). Inert in single-tenant apps
    # (never registered when Partitia::Tenanted is absent).
    #
    # ONE code path for both planes (ADR 0003 §2): `context` responds to #name and
    # #owner_email — a Tenant for tenant provisioning, Partitia::Tenanted's platform
    # struct for the reserved-database run. Both seed the Account singleton plus a
    # root principal (the tenant owner / the platform owner), unclaimed and with
    # no link token: root's first-sign-in token comes from Partitia::Iam::Bootstrap
    # (`bin/rails partitia:iam:bootstrap`), the one place a plaintext token is
    # handed out. A raise propagates and aborts provisioning (deliberate).
    class TenantSeeder
      include Partitia::Support::Instrumentable
      include Partitia::Support::Logging

      class << self
        # Provisioning-hook span (iam.tenant_seeder.seed): seeds the Account
        # singleton + root principal into a freshly provisioned database. Nests
        # under partitia_tenanted.provisioning.run. Returns the root principal.
        def call(context)
          instrument(:seed, account: context.name) do
            Partitia::Iam::Account.instance(name: context.name)

            root = Partitia::Iam::HumanPrincipal.create!(
              root: true,
              name: context.owner_email,
              email: context.owner_email
            )
            # Account name is fine; log the root id, not the seeded email.
            logger.info { "seed: account=#{context.name} root principal seeded id=#{root.id}" }
            root
          rescue => e
            # A raise aborts provisioning (deliberate) — leave a line before it
            # propagates. Class only; the message may carry the seeded email.
            logger.warn { "seed aborted: #{e.class}" }
            raise
          end
        end
      end
    end
  end
end
