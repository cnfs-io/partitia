require "rails_helper"

# /login and /callback share the :sign_in limit (Partitia::Support::RateLimiting):
# 20 per client IP per minute by default. Past it, a 429 system page before any
# hook or IdP round trip.
RSpec.describe "broker sessions rate limit", type: :request do
  before do
    Partitia::Cognito.provider = oidc_provider
    stub_oidc_discovery
  end

  it "registers the :sign_in default" do
    expect(Partitia::Support::RateLimit.fetch(:sign_in)).to eq(to: 20, within: 60)
  end

  it "answers 429 with the system page past the limit, across login and callback" do
    events = []
    callback = ->(*, payload) { events << payload }

    ActiveSupport::Notifications.subscribed(callback, "partitia_cognito.sessions_controller.rate_limited") do
      10.times { get "/auth/login" }
      10.times { get "/auth/callback", params: { state: "x", code: "y" } }
      expect(response).to have_http_status(:redirect)

      get "/auth/login", headers: { "Accept" => "text/html" }
    end

    expect(response).to have_http_status(:too_many_requests)
    expect(response.body).to include("<h1>Too many requests</h1>")
    expect(events.size).to eq(1)
    expect(events.first).to include(limit: "sign_in", action: "new")
  end

  it "does not limit logout" do
    21.times { delete "/auth/logout" }

    expect(response).to have_http_status(:redirect)
  end

  it "counts per client IP" do
    20.times { get "/auth/login" }

    get "/auth/login", env: { "REMOTE_ADDR" => "10.9.9.9" }
    expect(response).to have_http_status(:redirect)
  end
end
