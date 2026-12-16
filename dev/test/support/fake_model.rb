# A stand-in for an ActiveRecord class: each finder returns its queued values in turn
# (repeating the last), and every call is recorded so tests can count queries.
class FakeModel
  attr_reader :calls, :relation

  def initialize(name = "Bundle", relation: Object.new, **returns)
    @name = name
    @relation = relation
    @returns = returns.transform_values { |v| Array(v).dup }
    @returns.each_key { |k| @returns[k] = [ nil ] if @returns[k].empty? }
    @calls = []
  end

  def returns(method, *values)
    @returns[method] = values
    self
  end

  def all = relation
  def to_s = @name

  %i[find first last create].each do |method|
    define_method(method) do |*args|
      @calls << [ method, *args ]
      queue = @returns.fetch(method) { raise NoMethodError, "unexpected #{method}" }
      value = queue.size > 1 ? queue.shift : queue.first
      value.respond_to?(:call) ? value.call(*args) : value
    end
  end

  def count(method, *args)
    @calls.count { |c| c.first == method && (args.empty? || c.drop(1) == args) }
  end
end
