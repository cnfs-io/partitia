require "test_helper"

class Partitia::Support::Telemetry::ConfigTest < ActiveSupport::TestCase
  Config = Partitia::Support::Telemetry::Config

  test "is a Partitia::Support::Config named partitia_telemetry" do
    assert_equal Partitia::Support::Config, Config.superclass
    assert_equal "partitia_telemetry", Config.config_name
  end

  # defaults

  test "defaults point at pcm's telemetry collector, report no errors, subscribe to partitia" do
    clean do
      assert_equal "http://localhost:4318", Config.otlp_endpoint
      assert_nil Config.error_dsn
      assert_same false, Config.error_reporting?
      assert_equal %w[partitia], Config.prefix_list
      assert_nil Config.service_name
      assert_same true, Config.rack_tracing
    end
  end

  test "has no service name outside a Rails app" do
    clean { assert_nil Config.resolved_service_name }
  end

  test "derives the service name from the Rails app's module, underscored" do
    app = Class.new
    app.define_singleton_method(:module_parent_name) { "MyShop" }
    rails = Module.new
    rails.define_singleton_method(:application) { app.new }

    stub_const("Rails", rails)

    clean { assert_equal "my_shop", Config.resolved_service_name }
  end

  # PARTITIA_TELEMETRY_* overrides

  test "reads each setting from PARTITIA_TELEMETRY_* in ENV" do
    clean(
      "PARTITIA_TELEMETRY_SERVICE_NAME" => "shop",
      "PARTITIA_TELEMETRY_OTLP_ENDPOINT" => "http://collector:4318/",
      "PARTITIA_TELEMETRY_ERROR_DSN" => "http://key@glitchtip:8000/1",
      "PARTITIA_TELEMETRY_PREFIXES" => "partitia,myapp"
    ) do
      assert_equal "shop", Config.resolved_service_name
      assert_equal "http://collector:4318/v1/traces", Config.sdk_traces_endpoint
      assert_same true, Config.error_reporting?
      assert_equal %w[partitia myapp], Config.prefix_list
      assert_equal %w[partitia myapp], Partitia::Support::Telemetry.prefixes
    end
  end

  # families

  test "subscribes to each family registered with support, after the configured prefixes" do
    Partitia::Support.stub(:component_namespaces, Set["Partitia", "Appwork"]) do
      Partitia::Support::Telemetry.reset_prefixes!

      assert_equal %w[partitia appwork], Partitia::Support::Telemetry.prefixes
    end
  ensure
    Partitia::Support::Telemetry.reset_prefixes!
  end

  # rack_tracing

  { "false" => false, "0" => false, "no" => false, "true" => true, "1" => true }.each do |value, expected|
    test "rack_tracing is #{expected} with PARTITIA_TELEMETRY_RACK_TRACING=#{value}" do
      clean("PARTITIA_TELEMETRY_RACK_TRACING" => value) do
        assert_same expected, Config.rack_tracing
      end
    end
  end

  # OTEL_* precedence for the SDK

  test "hands the SDK the config's values when no OTEL_* var is set" do
    clean("PARTITIA_TELEMETRY_SERVICE_NAME" => "shop") do
      assert_equal "shop", Config.sdk_service_name
      assert_equal "http://localhost:4318/v1/traces", Config.sdk_traces_endpoint
    end
  end

  test "defers the service name to OTEL_SERVICE_NAME" do
    clean("PARTITIA_TELEMETRY_SERVICE_NAME" => "shop", "OTEL_SERVICE_NAME" => "other") do
      assert_nil Config.sdk_service_name
    end
  end

  %w[OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_TRACES_ENDPOINT OTEL_TRACES_EXPORTER].each do |var|
    test "defers the exporter to #{var}" do
      clean(var => "x") { assert_nil Config.sdk_traces_endpoint }
    end
  end

  private

  # Clear every OTEL_* var the config consults, so the host shell can't leak in.
  def clean(extra = {}, &block)
    otel = (%w[OTEL_SERVICE_NAME] + Config::OTEL_EXPORTER_ENV).to_h { |k| [ k, nil ] }
    with_env(otel.merge(extra), &block)
  end
end
