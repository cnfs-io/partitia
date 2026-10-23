require "rails_helper"

# WS5/WS6: the platform console guard, run by every console controller
# (partitia-ui's tenant console; the dummy's /platform-console stand-in here).
RSpec.describe "platform console guard", type: :request do
  it "denies access by default (an unconfigured console is closed)" do
    get "/platform-console", headers: { "HOST" => "example.com" }
    expect(response).to have_http_status(:forbidden)
  end

  it "allows access when a permissive guard is configured" do
    Partitia::Tenanted.platform_console_guard = -> { } # no render/redirect -> proceed

    get "/platform-console", headers: { "HOST" => "example.com" }

    expect(response).to have_http_status(:ok)
  end

  it "draws no tenant console: its screens are partitia-ui's (ADR 0008)" do
    expect { Rails.application.routes.recognize_path("/tenants") }.to raise_error(ActionController::RoutingError)
  end
end
