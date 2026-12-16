require "test_helper"

class Partitia::Tenanted::TenantTest < ActiveSupport::TestCase
  def build_tenant(**overrides)
    Partitia::Tenanted::Tenant.new({ name: "Acme", subdomain: "acme", owner_email: "owner@acme.test" }.merge(overrides))
  end

  test "requires name, subdomain, and owner_email" do
    tenant = Partitia::Tenanted::Tenant.new
    tenant.valid?

    assert_empty %i[name subdomain owner_email] - tenant.errors.attribute_names
  end

  test "requires a unique subdomain" do
    create_tenant!(subdomain: "acme")

    assert_not build_tenant(subdomain: "acme").valid?
  end

  test "assigns a handle on create from the Crockford-ish alphabet" do
    tenant = build_tenant
    tenant.valid?
    charset = Regexp.escape(Partitia::Tenanted::Tenant::HANDLE_ALPHABET.join)

    assert_match(/\A[#{charset}]{#{Partitia::Tenanted::Tenant::HANDLE_LENGTH}}\z/, tenant.handle)
  end

  test "never emits an ambiguous character (0/1/i/l/o/u)" do
    100.times do
      handle = build_tenant.tap(&:valid?).handle

      assert_no_match(/[01ilou]/, handle)
    end
  end

  test "generates distinct handles across tenants" do
    a = create_tenant!(subdomain: "aaa")
    b = create_tenant!(subdomain: "bbb")

    assert_not_equal a.handle, b.handle
  end

  test "rejects a duplicate handle" do
    existing = create_tenant!(subdomain: "acme")

    assert_not build_tenant(subdomain: "other", handle: existing.handle).valid?
  end

  test "never emits the reserved platform handle, retrying past it" do
    tenant = build_tenant
    # First candidate is the reserved value; the generator must reject it and
    # retry rather than assign it.
    candidates = [ Partitia::Tenanted::RESERVED_HANDLE, "abcdefgh" ]
    tenant.stub(:generate_handle_candidate, -> { candidates.shift }) do
      tenant.valid?
    end

    assert_equal "abcdefgh", tenant.handle
  end

  test "rejects a handle change on a persisted record" do
    tenant = create_tenant!(subdomain: "acme")
    tenant.handle = "changed01"

    assert_not tenant.valid?
    assert_predicate tenant.errors[:handle], :present?
  end

  test "allows the mutable subdomain to change" do
    tenant = create_tenant!(subdomain: "acme")
    tenant.subdomain = "acme-renamed"

    assert_predicate tenant, :valid?
  end

  test "rejects the reserved value as a handle" do
    assert_not build_tenant(handle: Partitia::Tenanted::RESERVED_HANDLE).valid?
  end

  test "rejects the reserved value as a subdomain" do
    assert_not build_tenant(subdomain: Partitia::Tenanted::RESERVED_HANDLE).valid?
  end
end
