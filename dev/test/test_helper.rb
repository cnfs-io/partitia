if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    add_filter "/test/"
    track_files "lib/**/*.rb"
  end
end

# No Rails boot: the Builder DSL and registries are dependency-free, and the console
# pieces under test (ShortcutPlanner, ConsoleMethods memoization, Prompt rendering)
# need only ActiveRecord::Base for model discovery, never a database connection or a
# live IRB session.
require "active_support"
require "active_support/test_case"
require "active_support/testing/autorun"
require "active_record"
require "partitia/dev"
require "partitia/dev/console"

Dir[File.join(__dir__, "support", "**", "*.rb")].sort.each { |file| require file }

class ActiveSupport::TestCase
  # The registries are process-global module state with no public reset; clear them
  # before every test so registrations never leak between tests.
  setup do
    %i[@namespaces @models @commands @prompt_segments @before_resets @reset_tasks].each do |ivar|
      Partitia::Dev.remove_instance_variable(ivar) if Partitia::Dev.instance_variable_defined?(ivar)
    end
    prompt = Partitia::Dev::Console::Prompt
    prompt.remove_instance_variable(:@segment_registry) if prompt.instance_variable_defined?(:@segment_registry)
  end

  # Swaps a top-level constant for the block, restoring it after.
  def with_const(name, value)
    had = Object.const_defined?(name, false)
    original = Object.const_get(name) if had
    Object.send(:remove_const, name) if had
    Object.const_set(name, value)
    yield
  ensure
    Object.send(:remove_const, name) if Object.const_defined?(name, false)
    Object.const_set(name, original) if had
  end
end
