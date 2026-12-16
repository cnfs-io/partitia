require "test_helper"

# WS3/WS6: request-level tenant resolution — subdomain -> Tenant lookup ->
# with_tenant(handle) — and the three-layer not-found seam.
class TenantResolutionTest < ActionDispatch::IntegrationTest
  test "resolves a known subdomain to its handle and runs the action in that context" do
    tenant = create_tenant!(subdomain: "acme")

    get "/probe", headers: { "HOST" => "acme.example.com" }

    assert_response :ok
    assert_equal "probe: #{tenant.handle}", response.body
  end

  test "queries the global registry once per request: the concern reuses the Rack layer's lookup" do
    create_tenant!(subdomain: "acme")
    get "/probe", headers: { "HOST" => "example.com" } # boot the middleware stack outside the count
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("partitia_tenanted_tenants") }

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      get "/probe", headers: { "HOST" => "acme.example.com" }
      get "/probe", headers: { "HOST" => "nope.example.com" }
    end

    assert_equal 2, queries.size
  end

  test "an unknown subdomain falls back to a plain 404 by default" do
    get "/probe", headers: { "HOST" => "nope.example.com" }

    assert_response :not_found
    assert_includes response.body, "Tenant 'nope' not found"
  end

  test "an unknown subdomain uses the configured tenant_not_found_handler when set" do
    Partitia::Tenanted.tenant_not_found_handler = ->(name) { render plain: "handler: #{name}", status: :not_found }

    get "/probe", headers: { "HOST" => "nope.example.com" }

    assert_response :not_found
    assert_equal "handler: nope", response.body
  end

  test "an unknown subdomain lets a controller override of #tenant_not_found win" do
    Partitia::Tenanted.tenant_not_found_handler = ->(name) { render plain: "handler: #{name}", status: :not_found }

    get "/probe-override", headers: { "HOST" => "nope.example.com" }

    assert_response :not_found
    assert_equal "override: nope", response.body
  end
end
