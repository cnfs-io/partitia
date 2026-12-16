require "partitia/iam/version"
require "partitia/iam/engine"

module Partitia
  module Iam
    # Engine-level configuration surface (ADR 0002 §4). Kept deliberately small:
    # the URN region and the server-side HMAC key for secret digests. The URN
    # partition is the app's, not iam's: Partitia::Support::UrnConfig (ADR 0007).
    #
    # A Partitia::Support::Config subclass (anyway_config) so every value resolves from
    # config/partitia_iam.yml → credentials.partitia_iam → ENV["PARTITIA_IAM_*"] with one precedence — the
    # family convention. Secrets flow through credentials/ENV, never a literal.
    #
    # region     — empty for IAM, mirroring AWS's global IAM service.
    # hmac_key   — server-side key for HMAC-SHA256 secret digests. Unset, it is
    #              derived from secret_key_base (Rails.application.key_generator),
    #              so every app has its own with nothing extra to manage. Set it
    #              (credentials / ENV) to keep digests valid across a
    #              secret_key_base rotation. Production refuses LEGACY_HMAC_KEY.
    # account_handle — the single-tenant account handle seam (see
    #              Partitia::Iam.current_account_handle below).
    # session_key — session key holding the canonical principal id
    #              (Partitia::Iam::Authenticatable).
    class Config < Partitia::Support::Config
      config_name :partitia_iam

      # The literal that was the default until 2026-12: public, so production refuses it
      # (Partitia::Iam.verify_production_config!).
      LEGACY_HMAC_KEY = "iam-development-hmac-key-not-a-secret"

      # Salt for the key derived from secret_key_base when hmac_key is unset.
      HMAC_KEY_SALT = "partitia_iam/hmac_key"

      attr_config :account_handle,
                  :hmac_key,
                  region: "",
                  session_key: :partitia_iam_user_id

      # The configured key, else one derived from secret_key_base. Derived on read,
      # not at class-body time, so it needs a booted app (Rails.application).
      def hmac_key
        super.presence || Rails.application.key_generator.generate_key(HMAC_KEY_SALT, 32)
      end
    end

    # Raised at boot when production would run on an insecure or unstable setting.
    class ConfigurationError < StandardError; end

    MINT_LOCK = Mutex.new
    private_constant :MINT_LOCK

    class << self
      # The memoized config singleton. Kept as the public read/write API the gem
      # and its specs already use (`Partitia::Iam.config.hmac_key`, `Partitia::Iam.config.account_handle = ...`).
      def config
        Config.instance
      end

      def configure
        yield config
      end

      # ROUTING SEAM (ADR 0002 / ADR 0003 boundary).
      #
      # The account handle stamped into AccessKey IDs and URNs. In single-tenant
      # mode there is no gem `Tenant` object present, so a real handle is minted
      # once per process and memoised here, not on the config (ADR 0002 §2:
      # single-tenant fills the account segment with a REAL handle, never a
      # sentinel). A host pins it via `Partitia::Iam.configure { |c| c.account_handle = ... }`
      # or PARTITIA_IAM_ACCOUNT_HANDLE; production single-tenant refuses to boot
      # without a pin (verify_production_config!), because each Puma worker would
      # mint its own.
      #
      # Under multi-tenancy the active tenant's handle IS the account handle: the
      # current-tenant string is the Tenant's routing handle after partitia-tenanted
      # keys databases by handle (Plan 001). Do NOT inline the handle anywhere
      # else; this is the one sanctioned source.
      #
      # Precedence: an explicit host pin wins; else the active tenant handle (when
      # tenanted and inside a tenant context); else the per-process mint.
      def current_account_handle
        config.account_handle.presence || tenanted_account_handle || minted_account_handle
      end

      # Forget the per-process minted handle (specs).
      def reset_minted_account_handle!
        @minted_account_handle = nil
      end

      # Production boot checks, run from the engine's after_initialize:
      # - hmac_key must not be the public LEGACY_HMAC_KEY;
      # - a single-tenant app (no partitia-tenanted) must pin account_handle, or every
      #   process (each Puma worker) mints its own and URNs differ between them.
      # Skipped where Partitia::Support.production_boot_checks? says so (outside
      # production, and during assets:precompile).
      def verify_production_config!(env: Rails.env, tenanted: defined?(Partitia::Tenanted))
        return unless Partitia::Support.production_boot_checks?(env)

        if config.hmac_key == Config::LEGACY_HMAC_KEY
          raise ConfigurationError, "partitia-iam: hmac_key is the public development literal. Unset it " \
                                    "(it is then derived from secret_key_base) or set a real key in " \
                                    "credentials.partitia_iam.hmac_key / PARTITIA_IAM_HMAC_KEY"
        end

        return if tenanted || config.account_handle.present?

        raise ConfigurationError, "partitia-iam: no account_handle pinned in a single-tenant production app; " \
                                  "each process would mint its own and URNs would differ between workers. " \
                                  "Pin it: c.account_handle in config/initializers/partitia_iam.rb " \
                                  "or PARTITIA_IAM_ACCOUNT_HANDLE"
      end

      private

      # Unpinned, the handle lives as long as this process: say so once, outside tests
      def minted_account_handle
        @minted_account_handle || MINT_LOCK.synchronize do
          @minted_account_handle ||= Partitia::Iam::Handle.generate.tap do |handle|
            next if defined?(Rails) && Rails.env.test?

            Rails.logger&.warn("partitia-iam: no account_handle pinned; minted #{handle} for this process, " \
                               "so URNs differ between processes and change on the next boot. Pin it: " \
                               "c.account_handle in config/initializers/partitia_iam.rb or PARTITIA_IAM_ACCOUNT_HANDLE")
          end
        end
      end

      # The active tenant handle when running under partitia-tenanted inside a tenant
      # context, else nil. Guarded so single-tenant apps (no partitia-tenanted, no
      # activerecord-tenanted) never reach this branch. The current-tenant accessor
      # was verified against activerecord-tenanted 0.7.0 and again on 0.9.0
      # (ActiveRecord::Tenanted.connection_class.current_tenant).
      def tenanted_account_handle
        return nil unless defined?(Partitia::Tenanted) && defined?(ActiveRecord::Tenanted)

        klass = ActiveRecord::Tenanted.connection_class
        return nil unless klass.respond_to?(:current_tenant)

        klass.current_tenant.presence
      end
    end
  end
end
