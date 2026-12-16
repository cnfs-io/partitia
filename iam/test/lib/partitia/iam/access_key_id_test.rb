require "test_helper"

class Partitia::Iam::AccessKeyIdTest < ActiveSupport::TestCase
  AccessKeyId = Partitia::Iam::AccessKeyId
  HANDLE = "a7f3k2xy"

  test "generate / parse round-trip produces a parseable, valid, self-describing key" do
    key = AccessKeyId.generate(account_handle: HANDLE)

    assert key.start_with?("iam_v1_#{HANDLE}_")
    parsed = AccessKeyId.parse(key)

    assert_predicate parsed, :valid?
    assert_equal "v1", parsed.version
    assert_equal HANDLE, parsed.account_handle
    assert_equal AccessKeyId::RANDOM_LEN, parsed.random.length
    assert_equal AccessKeyId::CHECKSUM_LEN, parsed.checksum.length
  end

  test "generate / parse round-trip recovers the account handle by plain split (no obfuscation)" do
    key = AccessKeyId.generate(account_handle: HANDLE)

    assert_equal HANDLE, key.split("_")[2]
  end

  test "tamper detection rejects a key whose body was altered (checksum mismatch)" do
    key = AccessKeyId.generate(account_handle: HANDLE)
    # Flip a character in the random segment (keep it in-alphabet).
    tampered = key.dup
    i = "iam_v1_#{HANDLE}_".length
    tampered[i] = tampered[i] == "q" ? "r" : "q"

    assert_not_predicate AccessKeyId.parse(tampered), :valid?
    assert_same false, AccessKeyId.valid?(tampered)
  end

  test "tamper detection rejects malformed / foreign keys without raising" do
    [ "", "nope", "iam_v1_#{HANDLE}", "aws_v1_#{HANDLE}_abcdef", "iam__#{HANDLE}_abcdef" ].each do |bad|
      assert_nothing_raised { AccessKeyId.parse(bad) }
      assert_same false, AccessKeyId.valid?(bad)
    end
  end

  test "carries the greppable fixed prefix and version position" do
    key = AccessKeyId.generate(account_handle: HANDLE)

    assert_match(/\Aiam_v1_/, key)
  end
end
