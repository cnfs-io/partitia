require "test_helper"
require "open3"
require "rbconfig"

# The console wiring loads only from the Railtie's `console` block, never because the gem
# was required; and nothing loads pry. This process already loaded the wiring
# (test_helper), so each side is checked in a fresh Ruby.
class Partitia::Dev::LoadingTest < ActiveSupport::TestCase
  test "does not load the console wiring when only the gem is required" do
    assert_equal %w[nil nil], loaded_after(%w[partitia/dev])
  end

  test "loads it, and no pry, with the console wiring" do
    assert_equal %w["constant" nil], loaded_after(%w[partitia/dev partitia/dev/console])
  end

  test "Prompt.install! expands %P in IRB's prompt to the rendered segments, at each prompt" do
    prompt = Partitia::Dev::Console::Prompt
    prompt.install!
    prompt.register_segment { "acme" }
    irb = IRB::Irb.allocate

    assert_equal "crm(dev)[acme]:001> ", irb.send(:format_prompt, "crm(dev)%P:%03n> ", nil, 0, 1)
    prompt.segment_registry.clear

    assert_equal "crm(dev):002> ", irb.send(:format_prompt, "crm(dev)%P:%03n> ", nil, 0, 2)
  end

  private
    def loaded_after(requires)
      script = requires.map { |r| "require #{r.inspect}" }.join(";") +
               ";print [defined?(Partitia::Dev::Console::IRBConsole), defined?(Pry)].map(&:inspect).join(',')"
      lib = File.expand_path("../../../lib", __dir__)
      out, err, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-e", script)
      raise "subprocess failed: #{err}" unless status.success?

      out.split(",")
    end
end
