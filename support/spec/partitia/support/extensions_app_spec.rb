require "json"
require "open3"
require "rbconfig"

# Extensions on a booted Rails app (spec/fixtures/extensions_app), each case in its own
# process: boot, a code reload and production are global to a process, and this suite runs
# without Rails.
RSpec.describe "Partitia::Support extensions in a Rails app" do
  def boot(scenario, env: "development", reload: false)
    vars = { "SCENARIO" => scenario, "RAILS_ENV" => env, "RELOAD" => (reload ? "1" : nil) }
    out, status = Open3.capture2e(vars, RbConfig.ruby, "-I", File.expand_path("../../../lib", __dir__),
                                     File.expand_path("../../fixtures/extensions_app/app.rb", __dir__))
    line = out.lines.reverse.find { |l| l.start_with?("{") }
    raise "#{scenario} printed no result (#{status}):\n#{out}" unless line

    JSON.parse(line, symbolize_names: true)
  end

  it "applies the extension at boot and again after a code reload" do
    result = boot("ok", reload: true)

    expect(result[:before]).to include(extended: true, host_label: "hosted widget", association: true)
    expect(result[:after]).to include(extended: true, host_label: "hosted widget", association: true)
    expect(result[:after][:id]).not_to eq(result[:before][:id]) # a new class: the reload happened
  end

  it "applies it in production (eager loaded)" do
    expect(boot("ok", env: "production")[:before]).to include(extended: true, association: true)
  end

  %w[development production].each do |env|
    it "refuses a replacing module at boot in #{env}" do
      expect(boot("replacing", env: env)).to include(error: "Partitia::Support::Extensions::Conflict",
                                                     message: /Host::ReplacingExtension would replace Acme::Widget's \.recent/)
    end
  end

  {
    "unknown_model" => /unknown model Acme::Nope/,
    "unknown_module" => /unknown module Host::Nope/,
    "no_point" => /Acme::Plain is not an extension point/
  }.each do |scenario, message|
    it "raises at boot on #{scenario.tr('_', ' ')}" do
      expect(boot(scenario)).to include(error: "Partitia::Support::Extensions::Error", message: message)
    end
  end
end
