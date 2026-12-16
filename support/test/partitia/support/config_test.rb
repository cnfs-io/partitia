# frozen_string_literal: true

require "test_helper"

class Partitia::Support::ConfigTest < ActiveSupport::TestCase
  # A representative subclass, as a CNFS gem would define it.
  setup do
    @config_class = Class.new(Partitia::Support::Config) do
      config_name :widget
      attr_config :issuer, session_ttl: 3600
      coerce_types session_ttl: :integer
    end
  end

  teardown do
    ENV.delete("WIDGET_ISSUER")
    ENV.delete("WIDGET_SESSION_TTL")
  end

  test "exposes defaults through the singleton delegation" do
    assert_equal 3600, @config_class.session_ttl
  end

  test "resolves ENV vars prefixed by the config name, with coercion" do
    ENV["WIDGET_ISSUER"] = "https://idp.example.com"
    ENV["WIDGET_SESSION_TTL"] = "7200"

    assert_equal "https://idp.example.com", @config_class.issuer
    assert_equal 7200, @config_class.session_ttl
  end

  test "memoizes one instance per subclass, resettable for tests" do
    first = @config_class.instance

    assert_same first, @config_class.instance

    @config_class.reset_instance!

    refute_same first, @config_class.instance
  end

  test "memoizes independently across subclasses" do
    other_class = Class.new(Partitia::Support::Config) { config_name :gadget }

    refute_same other_class.instance, @config_class.instance
  end

  test "works pre-boot without Rails loaded" do
    # The suite itself runs Rails-free; this documents the charter requirement.
    assert_nil defined?(Rails)
    assert_kind_of Partitia::Support::Config, @config_class.instance
  end

  # Stand-ins for anyway_config's optional loaders, registered as they would be
  # on a machine with ejson on PATH or DOPPLER_TOKEN set.
  def with_loader(id, values)
    Anyway.loaders.append(id, ->(**) { values })
    yield
  ensure
    Anyway.loaders.delete(id)
  end

  test "loaders: ignores ejson and doppler, which would override ENV depending on the machine" do
    ENV["WIDGET_ISSUER"] = "from-env"

    with_loader(:ejson, { "issuer" => "from-ejson" }) do
      with_loader(:doppler, { "issuer" => "from-doppler" }) do
        assert_equal "from-env", @config_class.new.issuer
      end
    end
  end

  test "loaders: still reads a loader the app adds itself" do
    with_loader(:vault, { "issuer" => "from-vault" }) do
      assert_equal "from-vault", @config_class.new.issuer
    end
  end

  test "loaders: lists every registered loader but ejson and doppler, subclasses included" do
    assert_equal Anyway.loaders.keys - %i[ejson doppler], Partitia::Support::Config.configuration_sources
    assert_equal Partitia::Support::Config.configuration_sources, @config_class.configuration_sources
  end

  test "loaders: lets a subclass choose its own sources, inherited by its subclasses" do
    env_only = Class.new(@config_class) { self.configuration_sources = [ :env ] }

    assert_equal [ :env ], Class.new(env_only).configuration_sources
    refute_equal [ :env ], @config_class.configuration_sources
  end
end
