# The payloads of every `name` notification the block emits.
module NotificationPayloads
  def payloads_for(name)
    out = []
    callback = ->(_name, _start, _finish, _id, payload) { out << payload }
    ActiveSupport::Notifications.subscribed(callback, name) { yield }
    out
  end

  # Asserts `hash` carries each of `expected`'s pairs (RSpec's `include(k: v)`).
  def assert_includes_pairs(expected, hash)
    assert_equal expected, hash.slice(*expected.keys), "expected #{hash.inspect} to include #{expected.inspect}"
  end
end
