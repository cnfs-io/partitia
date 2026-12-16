# frozen_string_literal: true

require "test_helper"

class Partitia::Support::RedactionConfigTest < ActiveSupport::TestCase
  teardown do
    Partitia::Support::RedactionConfig.reset_instance!
    ENV.delete("PARTITIA_REDACTION_ADDITIONAL_FIELDS")
  end

  test "ships the family-wide sensitive defaults" do
    Partitia::Support::RedactionConfig.reset_instance!

    fields = Partitia::Support::RedactionConfig.sensitive_fields

    %i[sub email access_key_id principal_id id_token code_verifier client_secret hmac_key].each do |field|
      assert_includes fields, field
    end
  end

  test "answers the predicate for a default field (string or symbol)" do
    Partitia::Support::RedactionConfig.reset_instance!

    assert_same true, Partitia::Support::RedactionConfig.sensitive_field?("email")
    assert_same true, Partitia::Support::RedactionConfig.sensitive_field?(:client_secret)
    assert_same false, Partitia::Support::RedactionConfig.sensitive_field?(:bundle_id)
  end

  test "extends via additional_fields WITHOUT dropping the defaults (merge)" do
    ENV["PARTITIA_REDACTION_ADDITIONAL_FIELDS"] = "ssn,date_of_birth"
    Partitia::Support::RedactionConfig.reset_instance!

    fields = Partitia::Support::RedactionConfig.sensitive_fields

    assert_includes fields, :ssn
    assert_includes fields, :date_of_birth
    assert_includes fields, :email # defaults retained
  end

  test "de-duplicates so the set is clean" do
    ENV["PARTITIA_REDACTION_ADDITIONAL_FIELDS"] = "email,email"
    Partitia::Support::RedactionConfig.reset_instance!

    assert_equal 1, Partitia::Support::RedactionConfig.sensitive_fields.count(:email)
  end

  # The guard shape 008 will consume: a payload leaks nothing when its keys have
  # no intersection with the sensitive set.
  test "supports the intersection guard against instrument payload keys" do
    Partitia::Support::RedactionConfig.reset_instance!

    clean = { bundle_id: 1, path: "/x" }
    leaky = { bundle_id: 1, email: "a@b.c", client_secret: "z" }

    assert_equal [], clean.keys & Partitia::Support::RedactionConfig.sensitive_fields
    assert_equal %i[client_secret email], (leaky.keys & Partitia::Support::RedactionConfig.sensitive_fields).sort
  end
end

class Partitia::Support::RedactionConfigFilterTest < ActiveSupport::TestCase
  RedactionConfig = Partitia::Support::RedactionConfig

  teardown do
    ActiveSupport.filter_parameters = @saved if @saved
    RedactionConfig.reset_instance!
    ENV.delete("PARTITIA_REDACTION_ADDITIONAL_FIELDS")
  end

  def with_app_filters(*filters)
    @saved = ActiveSupport.filter_parameters.dup
    ActiveSupport.filter_parameters += filters
  end

  test "masks the defaults at any depth, in hashes and arrays of hashes" do
    filtered = RedactionConfig.filter(id: 7, user: { email: "a@b.c", name: "Ada" }, links: [ { code: "c" } ])

    assert_equal({ id: 7, user: { email: "[FILTERED]", name: "Ada" }, links: [ { code: "[FILTERED]" } ] }, filtered)
  end

  test "matches the defaults exactly: sub and code are not subdomain and country_code" do
    filtered = RedactionConfig.filter(sub: "x", subdomain: "acme", country_code: "SG", session: "s")

    assert_equal({ sub: "[FILTERED]", subdomain: "acme", country_code: "SG", session: "[FILTERED]" }, filtered)
  end

  test "applies the app's filter_parameters, partial matches included" do
    with_app_filters(:passw, :token)

    filtered = RedactionConfig.filter(new_password: "p", reset_token: "t", title: "x")

    assert_equal({ new_password: "[FILTERED]", reset_token: "[FILTERED]", title: "x" }, filtered)
    assert RedactionConfig.sensitive_field?(:new_password)
  end

  test "additional_fields match partially, like filter_parameters" do
    ENV["PARTITIA_REDACTION_ADDITIONAL_FIELDS"] = "ssn,birth"
    RedactionConfig.reset_instance!

    filtered = RedactionConfig.filter(ssn: "1", date_of_birth: "d", nested: { patient_ssn: "2" })

    assert_equal({ ssn: "[FILTERED]", date_of_birth: "[FILTERED]", nested: { patient_ssn: "[FILTERED]" } }, filtered)
  end

  test "redact drops what filter would mask, nested values included" do
    redacted = RedactionConfig.redact(id: 7, email: "a@b.c", user: { email: "a@b.c", name: "Ada" })

    assert_equal({ id: 7, user: { name: "Ada" } }, redacted)
  end

  test "leaves the input alone" do
    payload = { email: "a@b.c" }
    RedactionConfig.filter(payload)

    assert_equal({ email: "a@b.c" }, payload)
  end
end
