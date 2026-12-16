require "test_helper"
require "tmpdir"

# A seed set's tenants (Partitia::Support::Seeds, cnfs-wpkl) go through real provisioning:
# found by subdomain or created (Tenant's after_create_commit provisions the database), loaded
# once ready, each into its own database. people.yml is partitia-iam's (its db/seed_schema.yml).
class Partitia::Tenanted::SeedsTest < ActiveSupport::TestCase
  setup do
    @dir = Dir.mktmpdir("seeds")
    File.write(File.join(@dir, "seed.yml"), <<~YAML)
      format: 1
      tenants:
        - { name: Acme, subdomain: acme, owner_email: owner@acme.test }
        - { name: Beta, subdomain: beta, owner_email: owner@beta.test }
      sign_in: { method: identity_by_email, issuer: http://idp.test/ }
    YAML
    File.write(File.join(@dir, "people.yml"), <<~YAML)
      yann: { name: Yann, email: yann@example.com }
      beth: { name: Beth, email: beth@example.com }
    YAML
  end

  teardown { FileUtils.rm_rf(@dir) }

  def principals(subdomain)
    handle = Partitia::Tenanted::Tenant.find_by!(subdomain: subdomain).handle
    ApplicationRecord.with_tenant(handle) do
      Partitia::Iam::HumanPrincipal.order(:name).map { |p| [ p.name, p.identity_links.map(&:subject) ] }
    end
  end

  test "provisions each tenant, then loads the set into it; a second run changes nothing" do
    provisioned = []
    Partitia::Tenanted.after_provision << ->(tenant) { provisioned << tenant.subdomain }

    result = Partitia::Support::Seeds.load(@dir)
    again = Partitia::Support::Seeds.load(@dir)

    assert_equal %w[acme beta], provisioned
    assert_equal 2, Partitia::Tenanted::Tenant.count
    expected = [ [ "Beth", [ "beth@example.com" ] ], [ "Yann", [ "yann@example.com" ] ] ]

    assert_equal expected, principals("acme")
    assert_equal expected, principals("beta")
    assert_equal({ created: 2, updated: 0, unchanged: 0 }, result.tenants["acme"]["people"])
    assert_equal({ created: 0, updated: 0, unchanged: 2 }, again.tenants["beta"]["people"])
    assert_equal [ %w[yann yann@example.com], %w[beth beth@example.com] ], result.sign_in
  end

  test "an existing tenant is loaded, not created again" do
    create_tenant!(subdomain: "acme")
    Partitia::Support::Seeds.load(@dir)

    assert_equal 1, Partitia::Tenanted::Tenant.where(subdomain: "acme").count
    assert_equal 2, principals("acme").size
  end

  test "waits until the tenant's database is ready" do
    asked = Hash.new(0)
    ready = ->(handle) { (asked[handle] += 1) > 2 && ApplicationRecord.tenant_exist?(handle) }
    tenancy = Partitia::Support::Seeds::Tenancy::Tenanted.new(timeout: 5, interval: 0.01, ready: ready)
    Partitia::Support::Seeds.load(@dir, tenancy: tenancy)

    assert_equal [ 3, 3 ], asked.values
    assert_equal 2, principals("beta").size
  end

  test "a tenant that never becomes ready raises" do
    tenancy = Partitia::Support::Seeds::Tenancy::Tenanted.new(timeout: 0.1, interval: 0.02, ready: ->(_) { false })
    error = assert_raises(Partitia::Support::Seeds::Error) { Partitia::Support::Seeds.load(@dir, tenancy: tenancy) }

    assert_match(/not ready/, error.message)
  end
end
