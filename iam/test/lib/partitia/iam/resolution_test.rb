require "test_helper"

class Partitia::Iam::ResolutionTest < ActiveSupport::TestCase
  Resolution = Partitia::Iam::Resolution

  def assertion(**overrides)
    { issuer: "https://idp.example", subject: "sub-1", email: "uma@x.test", email_verified: true, name: "Uma" }.merge(overrides)
  end

  test ":jit creates a principal + link for an unknown identity, carrying email/name" do
    result = Resolution.resolve(assertion: assertion, policy: :jit)

    assert_predicate result, :success?
    assert_equal "uma@x.test", result.principal.email
    assert_equal "Uma", result.principal.name
    assert_equal [ [ "https://idp.example", "sub-1" ] ], result.principal.identity_links.pluck(:issuer, :subject)
  end

  test ":jit is idempotent — a repeat login reuses the same principal" do
    first = Resolution.resolve(assertion: assertion, policy: :jit)
    second = Resolution.resolve(assertion: assertion, policy: :jit)

    assert_equal first.principal, second.principal
    assert_equal 1, Partitia::Iam::HumanPrincipal.count
  end

  test ":jit returns the linked principal for a known identity" do
    created = Resolution.resolve(assertion: assertion, policy: :jit).principal
    again = Resolution.resolve(assertion: assertion, policy: :jit)

    assert_equal created, again.principal
  end

  test ":jit creates nothing for an email the IdP has not verified" do
    [ { email_verified: false }, { email_verified: nil }, { email_verified: "false" }, { email: nil } ].each do |claims|
      result = Resolution.resolve(assertion: assertion(**claims), policy: :jit)

      assert_equal Resolution::UNVERIFIED_EMAIL, result.failure_reason, claims.inspect
    end
    assert_equal 0, Partitia::Iam::HumanPrincipal.count
    assert_equal 0, Partitia::Iam::IdentityLink.count
  end

  test ":jit signs in a known identity whatever its email says now" do
    created = Resolution.resolve(assertion: assertion, policy: :jit).principal

    assert_equal created, Resolution.resolve(assertion: assertion(email_verified: false), policy: :jit).principal
  end

  test ":jit creates a principal without a verified email when that is allowed, never in production" do
    Partitia::Iam.config.allow_unverified_email = true

    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      assert_equal Resolution::UNVERIFIED_EMAIL, Resolution.resolve(assertion: assertion(email_verified: false), policy: :jit).failure_reason
    end
    assert_predicate Resolution.resolve(assertion: assertion(email_verified: false), policy: :jit), :success?
  ensure
    Partitia::Iam::Config.reset_instance!
  end

  test ":jit binds root with its link token, and makes no new principal" do
    root = Partitia::Iam::HumanPrincipal.create!(name: "root", email: "root@acme.test", root: true)
    token = root.issue_link_token!

    result = Resolution.resolve(assertion: assertion(email_verified: false), policy: :jit, link_token: token)

    assert_equal root, result.principal
    assert_nil root.reload.link_token_digest
    assert_equal 1, Partitia::Iam::HumanPrincipal.count
  end

  test ":jit fails on a bad link token rather than making a principal" do
    result = Resolution.resolve(assertion: assertion, policy: :jit, link_token: "iam_secret_bogus")

    assert_equal Resolution::INVALID_LINK_TOKEN, result.failure_reason
    assert_equal 0, Partitia::Iam::HumanPrincipal.count
  end

  test ":invite_only returns the linked principal for a known identity" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "op")
    principal.identity_links.create!(issuer: assertion[:issuer], subject: assertion[:subject])

    result = Resolution.resolve(assertion: assertion, policy: :invite_only)

    assert_equal principal, result.principal
  end

  test ":invite_only fails closed for an unknown identity with no token" do
    result = Resolution.resolve(assertion: assertion, policy: :invite_only)

    assert_not_predicate result, :success?
    assert_equal Resolution::UNKNOWN_IDENTITY, result.failure_reason
    assert_equal 0, Partitia::Iam::HumanPrincipal.count
  end

  test ":invite_only binds and consumes a valid link token, then rejects its reuse" do
    principal = Partitia::Iam::HumanPrincipal.create!(name: "invitee")
    token = principal.issue_link_token!

    result = Resolution.resolve(assertion: assertion, policy: :invite_only, link_token: token)

    assert_equal principal, result.principal
    assert_nil principal.reload.link_token_digest

    # A different assertion replaying the same (now consumed) token fails.
    replay = Resolution.resolve(assertion: assertion(subject: "sub-2"), policy: :invite_only, link_token: token)

    assert_equal Resolution::INVALID_LINK_TOKEN, replay.failure_reason
  end

  test ":invite_only rejects a wrong or expired token" do
    Partitia::Iam::HumanPrincipal.create!(name: "invitee").issue_link_token!

    wrong = Resolution.resolve(assertion: assertion, policy: :invite_only, link_token: "iam_secret_bogus")

    assert_equal Resolution::INVALID_LINK_TOKEN, wrong.failure_reason
  end

  test ":invite_only bootstraps a seeded root end-to-end (invite_only + token)" do
    root = Partitia::Iam::HumanPrincipal.create!(name: "root", email: "root@acme.test", root: true)
    token = root.issue_link_token!

    result = Resolution.resolve(assertion: assertion(email: "root@acme.test"), policy: :invite_only, link_token: token)

    assert_equal root, result.principal
    assert_same true, result.principal.root?
  end

  test "an unknown or absent policy fails closed" do
    assert_equal Resolution::INVALID_POLICY, Resolution.resolve(assertion: assertion, policy: :bogus).failure_reason
    assert_equal Resolution::INVALID_POLICY, Resolution.resolve(assertion: assertion, policy: nil).failure_reason
  end
end
