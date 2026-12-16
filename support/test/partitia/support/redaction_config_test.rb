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
