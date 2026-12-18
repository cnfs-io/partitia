# partitia-signin configuration (authentication broker).
#
# Two distinct kinds of setting live here:
#   * PROVIDER CONNECTION CONFIG — data (issuer, client_id, client_secret,
#     scopes), read from Partitia::Signin::Config. That subclass resolves each value
#     from config/partitia_signin.yml → credentials.partitia_signin → ENV["PARTITIA_SIGNIN_*"].
#     Never inline a secret and never bare-fetch it from ENV here.
#   * INVERSION SLOTS — callables the host wires (identity_resolver,
#     policy_resolver, redirect paths). Two of them (provider, identity_resolver)
#     have NO default and raise ConfigurationError if left unset.

# --- Provider (REQUIRED) --------------------------------------------------
#
# Register the Authentik (OIDC) provider and make it active. Its connection
# values come from Partitia::Signin::Config — set them where they belong:
#
#   * issuer / client_id — non-secret. In config/partitia_signin.yml (the
#     installer wrote one pointing development at pcm's Authentik: `pcm up
#     authentik`), or override with PARTITIA_SIGNIN_ISSUER / PARTITIA_SIGNIN_CLIENT_ID.
#     Authentik's OIDC issuer is per-application:
#         http://localhost:9000/application/o/<app-slug>/
#   * client_secret — SECRET. Put it in Rails credentials (never inline it):
#         bin/rails credentials:edit
#         partitia_signin:
#           client_secret: <value>
#     or supply PARTITIA_SIGNIN_CLIENT_SECRET in the environment.
#
# The redirect URI you register in Authentik is your engine mount + "/callback"
# (e.g. http://localhost:3000/auth/callback).
Partitia::Signin::Providers::Registry.register(
  :authentik,
  Partitia::Signin::Providers::Authentik.new(
    issuer:        Partitia::Signin::Config.issuer,
    client_id:     Partitia::Signin::Config.client_id,
    client_secret: Partitia::Signin::Config.token_secret,
    scopes:        Partitia::Signin::Config.scopes
  )
)

Partitia::Signin.provider = Partitia::Signin::Providers::Registry.fetch(:authentik)

# --- Identity resolver: the broker -> IAM seam (REQUIRED) -----------------
#
# A callable (assertion, policy, link_token) -> result, where result responds
# to #success?, #principal (which responds to #id), and #failure_reason
# (ADR 0004). This is the ONE place the broker touches iam; the reference is
# resolved lazily so the two gems stay independent (neither requires the other).
Partitia::Signin.identity_resolver = ->(assertion, policy, link_token) {
  Partitia::Iam::Resolution.resolve(assertion:, policy:, link_token:)
}

# --- Policy resolver ------------------------------------------------------
#
# Maps a request to the policy IAM applies. Left unset, the gem default fails
# CLOSED to :invite_only: an identity signs in only once it is linked to a
# principal. The first one is root, claimed with its bootstrap link token:
#
#   bin/rails partitia:iam:bootstrap        # TENANT=<subdomain> when multi-tenant
#   -> LINK_TOKEN=…; sign in once at /auth/login?link_token=<it>
#
# JIT provisioning (any verified Authentik user gets a principal on the spot) is
# an opt-in, e.g. for a self-serve end-user app:
# Partitia::Signin.policy_resolver = ->(_request) { :jit }
#
# Per-route policy (e.g. JIT only on a dedicated signup path):
# Partitia::Signin.policy_resolver = ->(request) {
#   request.path.start_with?("/signup") ? :jit : :invite_only
# }

# --- Redirect targets (optional) ------------------------------------------
#
# Where to land after sign-in / sign-out. A string or a callable evaluated in
# controller context. Both default to "/". A failed sign-in lands on
# after_failure_path (default: after_sign_out_path) with the reason in
# flash[:alert]: point it at a page that renders the flash.
# Partitia::Signin.after_sign_in_path  = "/"
# Partitia::Signin.after_sign_out_path = "/"
# Partitia::Signin.after_failure_path  = "/"

# --- Session key (optional) -----------------------------------------------
#
# Holds the canonical principal id after a successful resolution. Must match
# Partitia::Iam.config.session_key (both default to :partitia_iam_user_id — leave alone unless you
# change both).
# Partitia::Signin.session_key = :partitia_iam_user_id
