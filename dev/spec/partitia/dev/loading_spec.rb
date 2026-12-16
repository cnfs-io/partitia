require "open3"
require "rbconfig"

# The console wiring loads only from the Railtie's `console` block, never because the gem
# was required; and nothing loads pry. This process already loaded the wiring
# (spec_helper), so each side is checked in a fresh Ruby.
RSpec.describe "loading partitia-dev" do
  def loaded_after(requires)
    script = requires.map { |r| "require #{r.inspect}" }.join(";") +
             ";print [defined?(Partitia::Dev::Console::IRBConsole), defined?(Pry)].map(&:inspect).join(',')"
    lib = File.expand_path("../../../lib", __dir__)
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-e", script)
    raise "subprocess failed: #{err}" unless status.success?

    out.split(",")
  end

  it "does not load the console wiring when only the gem is required" do
    expect(loaded_after(%w[partitia/dev])).to eq(%w[nil nil])
  end

  it "loads it, and no pry, with the console wiring" do
    expect(loaded_after(%w[partitia/dev partitia/dev/console])).to eq(%w["constant" nil])
  end
end

RSpec.describe Partitia::Dev::Console::Prompt, ".install!" do
  it "expands %P in IRB's prompt to the rendered segments, at each prompt" do
    described_class.install!
    described_class.register_segment { "acme" }
    irb = IRB::Irb.allocate

    expect(irb.send(:format_prompt, "crm(dev)%P:%03n> ", nil, 0, 1)).to eq("crm(dev)[acme]:001> ")
    described_class.segment_registry.clear
    expect(irb.send(:format_prompt, "crm(dev)%P:%03n> ", nil, 0, 2)).to eq("crm(dev):002> ")
  end
end
