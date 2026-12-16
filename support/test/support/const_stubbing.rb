# stub_const / hide_const for a Rails-free suite: set or remove a constant for one
# test, restored on teardown. Missing parent namespaces are created, and removed again.
module ConstStubbing
  def self.included(base)
    base.teardown { restore_stubbed_consts }
  end

  def stub_const(name, value)
    *path, leaf = name.split("::")
    parent = path.inject(Object) do |mod, segment|
      next mod.const_get(segment, false) if mod.const_defined?(segment, false)

      remember_const(mod, segment)
      mod.const_set(segment, Module.new)
    end
    remember_const(parent, leaf)
    parent.send(:remove_const, leaf) if parent.const_defined?(leaf, false)
    parent.const_set(leaf, value)
  end

  def hide_const(name)
    *path, leaf = name.split("::")
    parent = path.inject(Object) { |mod, segment| mod.const_get(segment, false) }
    remember_const(parent, leaf)
    parent.send(:remove_const, leaf)
  end

  private

  def stubbed_consts = (@stubbed_consts ||= [])

  def remember_const(mod, name)
    defined = mod.const_defined?(name, false)
    stubbed_consts << [ mod, name, defined, (mod.const_get(name, false) if defined) ]
  end

  def restore_stubbed_consts
    stubbed_consts.reverse_each do |mod, name, defined, original|
      mod.send(:remove_const, name) if mod.const_defined?(name, false)
      mod.const_set(name, original) if defined
    end
    stubbed_consts.clear
  end
end
