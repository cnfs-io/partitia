# What anfs said, kept a few seconds in this process: each toolkit verb runs its tool as a
# process (0.2-3 s), and the rail's counts and the organisation picker read the same lists on
# every page. Never across processes, never written anywhere: anfs's files stay the truth.
# ReadCache.clear forgets everything (the tests do, before each).
module ReadCache
  TTL = 20 # seconds

  @entries = {}
  @lock = Mutex.new

  module_function

  def fetch(key, ttl: TTL)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    hit = @lock.synchronize { @entries[key] }
    return hit.last if hit && hit.first > now

    value = yield
    @lock.synchronize { @entries[key] = [ now + ttl, value ] }
    value
  end

  def clear = @lock.synchronize { @entries.clear }
end
