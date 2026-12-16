require "test_helper"

# D6: the Rack-layer resolver the engine gives activerecord-tenanted's middleware,
# so mounted engines (cognito's /auth callback) run in the tenant's database.
class Partitia::Tenanted::RequestHandleTest < ActiveSupport::TestCase
  test "maps a registered subdomain to its tenant's handle" do
    tenant = create_tenant!(subdomain: "acme")

    assert_equal tenant.handle, Partitia::Tenanted.request_handle(FakeRequest.new(host: "acme.localhost"))
  end

  test "is nil for an unknown subdomain, no subdomain and the reserved handle" do
    create_tenant!(subdomain: "acme")

    assert_nil Partitia::Tenanted.request_handle(FakeRequest.new(host: "bogus.localhost"))
    assert_nil Partitia::Tenanted.request_handle(FakeRequest.new(host: "localhost"))
    assert_nil Partitia::Tenanted.request_handle(FakeRequest.new(host: "platform.localhost"))
  end

  test "follows the app's tenant_resolver" do
    tenant = create_tenant!(subdomain: "acme")
    Partitia::Tenanted.tenant_resolver = Partitia::Tenanted::Resolvers::Header.new

    request = FakeRequest.new(host: "localhost", headers: { "HTTP_X_TENANT_ID" => "acme" })

    assert_equal tenant.handle, Partitia::Tenanted.request_handle(request)
  end

  test "is what the engine hands activerecord-tenanted's middleware" do
    initializer = Partitia::Tenanted::Engine.initializers.find { |i| i.name == "partitia_tenanted.rack_tenant_selection" }
    config = Struct.new(:active_record_tenanted).new(ActiveSupport::OrderedOptions.new)
    app = Struct.new(:config).new(config)
    initializer.run(app)
    tenant = create_tenant!(subdomain: "acme")

    assert_equal tenant.handle, app.config.active_record_tenanted.tenant_resolver.call(FakeRequest.new(host: "acme.localhost"))
  end

  test "looks the tenant up once per request, keeping the result in request.env" do
    tenant = create_tenant!(subdomain: "acme")
    request = FakeRequest.new(host: "acme.localhost")
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("partitia_tenanted_tenants") }

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      2.times { Partitia::Tenanted.request_handle(request) }
      Partitia::Tenanted.request_resolution(request)
    end

    assert_equal 1, queries.size
    assert_equal Partitia::Tenanted::Resolution.new("acme", tenant.handle),
                 request.env[Partitia::Tenanted::REQUEST_RESOLUTION_KEY]
  end

  test "puts the tenant on the request's span (the server span partitia-support's telemetry traces)" do
    tenant = create_tenant!(subdomain: "acme")
    calls = []

    Partitia::Support::Instrumentable.stub(:set_span_context, ->(attributes) { calls << attributes }) do
      Partitia::Tenanted.request_handle(FakeRequest.new(host: "acme.localhost"))
      Partitia::Tenanted.request_handle(FakeRequest.new(host: "bogus.localhost"))
      Partitia::Tenanted.request_handle(FakeRequest.new(host: "localhost"))
    end

    assert_equal [
      { "tenant.subdomain" => "acme", "tenant.handle" => tenant.handle },
      { "tenant.subdomain" => "bogus", "tenant.handle" => nil }
    ], calls
  end
end
