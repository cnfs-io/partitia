require "test_helper"

# §1b: the switch_tenant around_action emits one
# partitia_tenanted.tenant_resolution.switch notification per request, whose payload
# makes the three resolution outcomes distinct (and carries the resolved handle).
# Asserted at the notification layer — no OTel SDK needed — exactly what
# partitia-support's telemetry would turn into a span.
class TenantResolutionInstrumentationTest < ActionDispatch::IntegrationTest
  # Collect the payloads of every switch event fired during the block. Uses the
  # auto-unsubscribing block form so no subscriber leaks between tests.
  def switch_payloads
    payloads = []
    callback = ->(_name, _start, _finish, _id, payload) { payloads << payload }
    ActiveSupport::Notifications.subscribed(
      callback, "partitia_tenanted.tenant_resolution.switch"
    ) { yield }
    payloads
  end

  test "records outcome=switched with the resolved handle on a known subdomain" do
    tenant = create_tenant!(subdomain: "acme")

    payloads = switch_payloads do
      get "/probe", headers: { "HOST" => "acme.example.com" }
    end

    assert_response :ok
    assert_equal 1, payloads.size
    assert_equal({ subdomain: "acme", outcome: "switched", handle: tenant.handle },
                 payloads.first.slice(:subdomain, :outcome, :handle))
  end

  test "records outcome=untenanted on the bare domain (no subdomain)" do
    payloads = switch_payloads do
      get "/probe", headers: { "HOST" => "example.com" }
    end

    assert_response :ok
    assert payloads.first.key?(:subdomain)
    assert_equal({ subdomain: nil, outcome: "untenanted" }, payloads.first.slice(:subdomain, :outcome))
    assert_not payloads.first.key?(:handle)
  end

  test "records outcome=not_found for a resolved-but-unknown subdomain" do
    payloads = switch_payloads do
      get "/probe", headers: { "HOST" => "nope.example.com" }
    end

    assert_response :not_found
    assert_equal({ subdomain: "nope", outcome: "not_found" }, payloads.first.slice(:subdomain, :outcome))
    assert_not payloads.first.key?(:handle)
  end
end

# Rails.event's context carries the tenant (support D6/D8): what an action reports, and what a
# job reports inside a tenant
class TenantEventContextTest < ActionDispatch::IntegrationTest
  test "an action's events carry the tenant and the request id" do
    tenant = create_tenant!(subdomain: "acme")
    reported = []
    recorder = Object.new.tap { |r| r.define_singleton_method(:emit) { |event| reported << event } }
    Rails.event.subscribe(recorder) { |event| event[:name] == "partitia_tenanted.test.probe" }
    callback = ->(*) { Rails.event.notify("partitia_tenanted.test.probe") }

    ActiveSupport::Notifications.subscribed(callback, "partitia_tenanted.tenant_resolution.switch") do
      get "/probe", headers: { "HOST" => "acme.example.com" }
    end

    assert_response :ok
    assert_equal tenant.handle, reported.last[:context][:tenant]
    assert_predicate reported.last[:context][:request_id], :present?
  ensure
    Rails.event.unsubscribe(recorder)
  end

  test "the tenant provider reads the tenant a job runs in" do
    tenant = create_tenant!(subdomain: "acme")

    ApplicationRecord.with_tenant(tenant.handle) do
      assert_equal tenant.handle, Partitia::Support::EventContext.provided[:tenant]
    end
    assert_nil Partitia::Support::EventContext.provided[:tenant]
  end
end
