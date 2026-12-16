# The broker's request flow, shared by the sessions integration tests.
module BrokerFlow
  extend ActiveSupport::Concern

  included do
    setup do
      stub_oidc_discovery
      Partitia::Cognito.provider = oidc_provider
      Partitia::Cognito.after_sign_in_path = "/home"
      Partitia::Cognito.after_sign_out_path = "/home"
    end
  end

  # Start a login and return the auth params the broker sent to the IdP (state
  # and nonce are echoed in the authorization URL). The session cookie carrying
  # the matching stash persists into the follow-up callback request.
  def start_login(params = {})
    get "/auth/login", params: params
    Rack::Utils.parse_query(URI(response.location).query)
  end
end
