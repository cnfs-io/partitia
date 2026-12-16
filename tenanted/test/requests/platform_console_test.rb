require "test_helper"

# WS5/WS6: the platform console guard, run by every console controller
# (partitia-ui's tenant console; the dummy's /platform-console stand-in here).
class PlatformConsoleTest < ActionDispatch::IntegrationTest
  test "denies access by default (an unconfigured console is closed)" do
    get "/platform-console", headers: { "HOST" => "example.com" }

    assert_response :forbidden
  end

  test "allows access when a permissive guard is configured" do
    Partitia::Tenanted.platform_console_guard = -> { } # no render/redirect -> proceed

    get "/platform-console", headers: { "HOST" => "example.com" }

    assert_response :ok
  end

  test "draws no tenant console: its screens are partitia-ui's (ADR 0008)" do
    assert_raises(ActionController::RoutingError) { Rails.application.routes.recognize_path("/tenants") }
  end
end
