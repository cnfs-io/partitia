require "test_helper"

# Production requirements on a Partitia::Support::Config: required_in_production (anyway_config's
# required ..., env: :production) and production_check, verified at boot by support's railtie.
class Partitia::Support::ConfigProductionTest < ActiveSupport::TestCase
  def config_class(&)
    klass = Class.new(Partitia::Support::Config) do
      def self.name = "ProbeConfig"
      config_name :partitia_probe
      attr_config :issuer, :key
    end
    klass.class_eval(&) if block_given?
    klass
  end

  teardown do
    Partitia::Support::Config.production_verified.reject! { |klass| klass.name == "ProbeConfig" }
    ENV.delete("PARTITIA_PROBE_ISSUER")
  end

  test "declaring a requirement puts the config on the list support verifies at boot" do
    plain = config_class
    checked = config_class { production_check("x") { true } }

    refute_includes Partitia::Support::Config.production_verified, plain
    assert_includes Partitia::Support::Config.production_verified, checked
  end

  test "required_in_production: anyway_config's required, only where production boot checks run" do
    Partitia::Support.stub(:production_boot_checks?, false) do
      assert_empty config_class { required_in_production :issuer }.required_attributes
    end
    Partitia::Support.stub(:production_boot_checks?, true) do
      Anyway::Settings.stub(:current_environment, "production") do
        klass = config_class { required_in_production :issuer }

        assert_equal [ :issuer ], klass.required_attributes
        error = assert_raises(Anyway::Config::ValidationError) { klass.verify_production!("production") }
        assert_match(/missing or empty: issuer/, error.message)

        ENV["PARTITIA_PROBE_ISSUER"] = "https://idp.example"
        klass.reset_instance!

        assert_equal "https://idp.example", klass.verify_production!("production").issuer
      end
    end
  end

  test "production_check: the failing checks' messages, on the loaded config" do
    klass = config_class do
      production_check("key is the literal") { key != "literal" }
      production_check("issuer is not https") { issuer.to_s.start_with?("https") }
    end
    klass.instance.key = "literal"

    error = assert_raises(Partitia::Support::Config::ProductionError) { klass.verify_production!("production") }
    assert_equal "partitia_probe: key is the literal; issuer is not https", error.message
    assert_kind_of Anyway::Config::ValidationError, error

    klass.instance.key = "real"
    klass.instance.issuer = "https://idp.example"

    assert_same klass.instance, klass.verify_production!("production")
  end

  test "skipped outside production and during assets:precompile" do
    klass = config_class { production_check("never") { false } }

    assert_nil klass.verify_production!("development")
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"

    assert_nil klass.verify_production!("production")
  ensure
    ENV.delete("SECRET_KEY_BASE_DUMMY")
  end
end
