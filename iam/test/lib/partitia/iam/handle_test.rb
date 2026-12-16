require "test_helper"

class Partitia::Iam::HandleTest < ActiveSupport::TestCase
  Handle = Partitia::Iam::Handle

  test ".generate produces a handle of the default length in the Crockford charset" do
    handle = Handle.generate

    assert_equal Handle::LENGTH, handle.length
    assert_match Handle::FORMAT, handle
  end

  test ".generate excludes the ambiguous characters 0/1/i/l/o/u" do
    joined = Array.new(200) { Handle.generate }.join

    assert_no_match(/[01ilou]/, joined)
  end

  test ".generate is effectively unique across generations" do
    handles = Array.new(500) { Handle.generate }

    assert_equal handles.length, handles.uniq.length
  end

  test ".valid? accepts a well-formed handle and rejects malformed input" do
    assert_same true, Handle.valid?(Handle.generate)
    assert_same false, Handle.valid?("has O and 1")
    assert_same false, Handle.valid?("short")
  end
end
