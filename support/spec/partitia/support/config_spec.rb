# frozen_string_literal: true

RSpec.describe Partitia::Support::Config do
  # A representative subclass, as a CNFS gem would define it.
  let(:config_class) do
    Class.new(described_class) do
      config_name :widget
      attr_config :issuer, session_ttl: 3600
      coerce_types session_ttl: :integer
    end
  end

  after do
    ENV.delete("WIDGET_ISSUER")
    ENV.delete("WIDGET_SESSION_TTL")
  end

  it "exposes defaults through the singleton delegation" do
    expect(config_class.session_ttl).to eq(3600)
  end

  it "resolves ENV vars prefixed by the config name, with coercion" do
    ENV["WIDGET_ISSUER"] = "https://idp.example.com"
    ENV["WIDGET_SESSION_TTL"] = "7200"

    expect(config_class.issuer).to eq("https://idp.example.com")
    expect(config_class.session_ttl).to eq(7200)
  end

  it "memoizes one instance per subclass, resettable for specs" do
    first = config_class.instance
    expect(config_class.instance).to be(first)

    config_class.reset_instance!
    expect(config_class.instance).not_to be(first)
  end

  it "memoizes independently across subclasses" do
    other_class = Class.new(described_class) { config_name :gadget }

    expect(config_class.instance).not_to be(other_class.instance)
  end

  it "works pre-boot without Rails loaded" do
    # The suite itself runs Rails-free; this documents the charter requirement.
    expect(defined?(Rails)).to be_nil
    expect(config_class.instance).to be_a(described_class)
  end

  describe "loaders" do
    # Stand-ins for anyway_config's optional loaders, registered as they would be
    # on a machine with ejson on PATH or DOPPLER_TOKEN set.
    def with_loader(id, values)
      Anyway.loaders.append(id, ->(**) { values })
      yield
    ensure
      Anyway.loaders.delete(id)
    end

    it "ignores ejson and doppler, which would override ENV depending on the machine" do
      ENV["WIDGET_ISSUER"] = "from-env"

      with_loader(:ejson, { "issuer" => "from-ejson" }) do
        with_loader(:doppler, { "issuer" => "from-doppler" }) do
          expect(config_class.new.issuer).to eq("from-env")
        end
      end
    end

    it "still reads a loader the app adds itself" do
      with_loader(:vault, { "issuer" => "from-vault" }) do
        expect(config_class.new.issuer).to eq("from-vault")
      end
    end

    it "lists every registered loader but ejson and doppler, subclasses included" do
      expect(described_class.configuration_sources).to eq(Anyway.loaders.keys - %i[ejson doppler])
      expect(config_class.configuration_sources).to eq(described_class.configuration_sources)
    end

    it "lets a subclass choose its own sources, inherited by its subclasses" do
      env_only = Class.new(config_class) { self.configuration_sources = [ :env ] }

      expect(Class.new(env_only).configuration_sources).to eq([ :env ])
      expect(config_class.configuration_sources).not_to eq([ :env ])
    end
  end
end
