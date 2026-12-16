# Replace (or hide) a constant for the duration of a block, then put back
# whatever was there. Minitest has no stub_const.
module ConstHelper
  HIDDEN = Object.new.freeze

  def stub_const(name, value)
    *path, const = name.split("::")
    parent = path.inject(Object) { |mod, part| mod.const_get(part, false) }
    defined = parent.const_defined?(const, false)
    original = parent.const_get(const, false) if defined
    parent.send(:remove_const, const) if defined
    parent.const_set(const, value) unless value.equal?(HIDDEN)
    yield
  ensure
    parent.send(:remove_const, const) if parent&.const_defined?(const, false)
    parent.const_set(const, original) if defined
  end

  def hide_const(name, &) = stub_const(name, HIDDEN, &)
end
