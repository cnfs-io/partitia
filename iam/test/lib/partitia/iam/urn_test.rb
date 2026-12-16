require "test_helper"

class Partitia::Iam::UrnTest < ActiveSupport::TestCase
  Urn = Partitia::Iam::Urn

  test ".build produces the AWS-shaped grammar with an empty region for IAM" do
    urn = Urn.build(account: "a7f3k2xy", resource_type: "user", resource_id: "alice")

    assert_equal "urn:partitia:iam::a7f3k2xy:user/alice", urn
  end

  test ".build takes the app's partition from PARTITIA_URN_PARTITION" do
    ENV["PARTITIA_URN_PARTITION"] = "acme"
    Partitia::Support::UrnConfig.reset_instance!

    urn = Urn.build(account: "a7f3k2xy", resource_type: "user", resource_id: "alice")

    assert_equal "urn:acme:iam::a7f3k2xy:user/alice", urn
  ensure
    ENV.delete("PARTITIA_URN_PARTITION")
    Partitia::Support::UrnConfig.reset_instance!
  end

  test ".build takes an explicit partition" do
    urn = Urn.build(account: "a7f3k2xy", resource_type: "user", resource_id: "alice", partition: "acme")

    assert urn.start_with?("urn:acme:iam:")
  end

  test ".parse parses a built URN back into its parts" do
    urn = Urn.build(account: "a7f3k2xy", resource_type: "access_key", resource_id: "iam_v1_x")
    parsed = Urn.parse(urn)

    assert_predicate parsed, :valid?
    assert_equal "partitia", parsed.partition
    assert_equal "iam", parsed.service
    assert_equal "", parsed.region
    assert_equal "a7f3k2xy", parsed.account
    assert_equal "access_key", parsed.resource_type
    assert_equal "iam_v1_x", parsed.resource_id
  end

  test ".parse rejects non-URN / foreign-service strings without raising" do
    [ "", "nope", "urn:partitia:s3::acct:bucket/x" ].each { |bad| assert_nothing_raised { Urn.parse(bad) } }
    assert_not_predicate Urn.parse("urn:partitia:s3::acct:bucket/x"), :valid?
    assert_not_predicate Urn.parse("nope"), :valid?
  end
end
