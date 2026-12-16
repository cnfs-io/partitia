require "test_helper"
require "rake"

class Partitia::Dev::Console::ConsoleMethodsTest < ActiveSupport::TestCase
  ConsoleMethods = Partitia::Dev::Console::ConsoleMethods
  Record = Struct.new(:persisted?)

  # .all.pluck(*args), answering only the columns the test asks for.
  class FakeRelation
    def pluck(*columns) = columns == %i[name age] ? [ [ "x", 1 ] ] : raise(ArgumentError, columns.inspect)
  end

  setup do
    @console = Object.new.extend(ConsoleMethods)
    @klass = FakeModel.new("Okf::Bundle", relation: FakeRelation.new)
    @console.def_model_shortcuts("ob", @klass)
  end

  test "#def_model_shortcuts defines the family on the console's singleton only" do
    %i[ob oba obc obf obf! obl obl! obp].each { |name| assert_respond_to @console, name }
    assert_not_respond_to Object.new.extend(ConsoleMethods), :ob
  end

  test "#def_model_shortcuts: ob returns the class, oba .all, obp .all.pluck(*args)" do
    assert_same @klass, @console.ob
    assert_same @klass.relation, @console.oba
    assert_equal [ [ "x", 1 ] ], @console.obp(:name, :age)
  end

  test "obf memoizes per id" do
    @klass.returns(:find, ->(id) { "record-#{id}" })

    assert_equal "record-3", @console.obf(3)
    assert_same @console.obf(3), @console.obf(3)
    assert_equal "record-4", @console.obf(4)
    assert_equal 1, @klass.count(:find, 3)
    assert_equal 1, @klass.count(:find, 4)
  end

  test "obf with no id memoizes .first" do
    @klass.returns(:first, "first")

    2.times { assert_equal "first", @console.obf }
    assert_equal 1, @klass.count(:first)
  end

  test "memoizes nil results too" do
    @klass.returns(:last, nil)

    2.times { @console.obl }

    assert_equal 1, @klass.count(:last)
  end

  test "obf! always refetches and overwrites the memo" do
    @klass.returns(:find, "old", "new")

    @console.obf(3)

    assert_equal "new", @console.obf!(3)
    assert_equal "new", @console.obf(3)
    assert_equal 2, @klass.count(:find)
  end

  test "obl memoizes and obl! refreshes" do
    @klass.returns(:last, "a", "b")

    assert_equal "a", @console.obl
    assert_equal "a", @console.obl
    assert_equal "b", @console.obl!
    assert_equal "b", @console.obl
  end

  test "obc creates with attributes and busts the obl memo when persisted" do
    record = Record.new(true)
    @klass.returns(:last, "old-last", "new-last").returns(:create, record)

    @console.obl

    assert_same record, @console.obc(name: "x")
    assert_equal 1, @klass.count(:create, { name: "x" })
    assert_equal "new-last", @console.obl
  end

  test "obc keeps the obl memo when the create fails" do
    @klass.returns(:last, "old-last", "new-last").returns(:create, Record.new(false))

    @console.obl
    @console.obc

    assert_equal 1, @klass.count(:create, {})
    assert_equal "old-last", @console.obl
  end

  test "obc leaves obf memos alone" do
    @klass.returns(:last, "old-last", "new-last").returns(:find, "found").returns(:create, Record.new(true))

    @console.obf(1)
    @console.obc
    @console.obf(1)

    assert_equal 1, @klass.count(:find)
  end

  test "#clear! clears every memo" do
    @klass.returns(:find, "f").returns(:last, "l")
    @console.obf(1)
    @console.obl

    assert_nil @console.clear!
    @console.obf(1)
    @console.obl

    assert_equal 2, @klass.count(:find)
    assert_equal 2, @klass.count(:last)
  end

  test "#clear! clears one family, by symbol or string" do
    @klass.returns(:find, "f").returns(:last, "l")
    @console.obf(1)
    @console.obl

    @console.clear!("obf")
    @console.obf(1)
    @console.obl

    assert_equal 2, @klass.count(:find)
    assert_equal 1, @klass.count(:last)
  end

  test "#shortcuts prints every family sorted and aligned, returning nil" do
    define_shortcut_families
    result = nil

    assert_output("ca   Chorus::Agent\ncap  Chorus::AgentProfile\nob   Okf::Bundle\n") { result = @console.shortcuts }
    assert_nil result
  end

  test "#shortcuts filters by prefix" do
    define_shortcut_families

    assert_output("ca   Chorus::Agent\ncap  Chorus::AgentProfile\n") { @console.shortcuts("ca") }
    assert_output("ob  Okf::Bundle\n") { @console.shortcuts(:o) }
    assert_output("") { @console.shortcuts("zz") }
  end

  test "#install_reload_memo_clear! makes reload! (and r) clear memos and still reload, idempotently" do
    reloads = []
    @console.define_singleton_method(:reload!) { |*| reloads << :reloaded }
    @klass.returns(:last, "a", "b")

    2.times { @console.install_reload_memo_clear! }

    @console.obl
    @console.reload!

    assert_equal "b", @console.obl
    @console.r

    assert_equal %i[reloaded reloaded], reloads
  end

  test "project reset registration accumulates before_project_reset hooks and reset tasks" do
    @console.before_project_reset { 1 }
    @console.before_project_reset # no block: ignored
    @console.project_reset_tasks << "okf:sync"

    assert_equal 1, @console.instance_variable_get(:@before_project_reset_hooks).size
    assert_equal [ "okf:sync" ], @console.project_reset_tasks
  end

  test "#deep_reenable re-enables a task and its prerequisites recursively" do
    with_rake_application do
      runs = []
      Rake::Task.define_task(:leaf) { runs << :leaf }
      Rake::Task.define_task(mid: :leaf) { runs << :mid }
      Rake::Task.define_task(top: :mid) { runs << :top }

      Rake::Task[:top].invoke
      Rake::Task[:top].invoke

      assert_equal %i[leaf mid top], runs

      @console.deep_reenable("top")
      Rake::Task[:top].invoke

      assert_equal %i[leaf mid top leaf mid top], runs
    end
  end

  test "#deep_reenable ignores unknown tasks" do
    with_rake_application { assert_nil @console.deep_reenable("nope:missing") }
  end

  private
    def define_shortcut_families
      @console.def_model_shortcuts("cap", FakeModel.new("Chorus::AgentProfile"))
      @console.def_model_shortcuts("ca", FakeModel.new("Chorus::Agent"))
    end

    def with_rake_application
      original = Rake.application
      Rake.application = Rake::Application.new
      yield
    ensure
      Rake.application = original
    end
end
