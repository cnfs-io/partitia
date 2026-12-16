require "test_helper"
require "json"
require "open3"
require "rbconfig"

# Extensions on a booted Rails app (test/fixtures/extensions_app), each case in its own
# process: boot, a code reload and production are global to a process, and this suite runs
# without Rails.
class Partitia::Support::ExtensionsAppTest < ActiveSupport::TestCase
  def boot(scenario, env: "development", reload: false)
    vars = { "SCENARIO" => scenario, "RAILS_ENV" => env, "RELOAD" => (reload ? "1" : nil) }
    out, status = Open3.capture2e(vars, RbConfig.ruby, "-I", File.expand_path("../../../lib", __dir__),
                                     File.expand_path("../../fixtures/extensions_app/app.rb", __dir__))
    line = out.lines.reverse.find { |l| l.start_with?("{") }
    raise "#{scenario} printed no result (#{status}):\n#{out}" unless line

    JSON.parse(line, symbolize_names: true)
  end

  test "applies the extension at boot and again after a code reload" do
    result = boot("ok", reload: true)

    expected = { extended: true, host_label: "hosted widget", association: true }

    assert_equal expected, result[:before].slice(*expected.keys)
    assert_equal expected, result[:after].slice(*expected.keys)
    refute_equal result[:before][:id], result[:after][:id] # a new class: the reload happened
  end

  test "applies it in production (eager loaded)" do
    seen = boot("ok", env: "production")[:before]

    assert_equal({ extended: true, association: true }, seen.slice(:extended, :association))
  end

  %w[development production].each do |env|
    test "refuses a replacing module at boot in #{env}" do
      result = boot("replacing", env: env)

      assert_equal "Partitia::Support::Extensions::Conflict", result[:error]
      assert_match(/Host::ReplacingExtension would replace Acme::Widget's \.recent/, result[:message])
    end
  end

  {
    "unknown_model" => /unknown model Acme::Nope/,
    "unknown_module" => /unknown module Host::Nope/,
    "no_point" => /Acme::Plain is not an extension point/
  }.each do |scenario, message|
    test "raises at boot on #{scenario.tr('_', ' ')}" do
      result = boot(scenario)

      assert_equal "Partitia::Support::Extensions::Error", result[:error]
      assert_match message, result[:message]
    end
  end

  test "the family's redaction joins the app's filter_parameters: Rails.event and request params" do
    result = boot("redaction")

    assert_equal({ id: 7, sub: "[FILTERED]", subdomain: "acme", user: { email: "[FILTERED]" }, ssn: "[FILTERED]" }, result[:event])
    assert_equal({ sub: "[FILTERED]", ssn: "[FILTERED]", q: "y" }, result[:params])
  end

  test "telemetry adds the trace id to the app's log tags, after its own" do
    assert_equal %w[request_id trace], boot("redaction")[:log_tags]
  end
end
