require "rails_helper"

# Partitia::Iam.verify_production_config!, run from the engine's after_initialize.
RSpec.describe "Partitia::Iam.verify_production_config!" do
  let(:config) { Partitia::Iam.config }

  def verify(env: "production", tenanted: false)
    Partitia::Iam.verify_production_config!(env:, tenanted:)
  end

  after { config.hmac_key = nil }

  it "does nothing outside production" do
    config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY

    expect { verify(env: "development") }.not_to raise_error
  end

  it "refuses the public development literal as the HMAC key" do
    config.account_handle = "pinned01"
    config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY

    expect { verify }.to raise_error(Partitia::Iam::ConfigurationError, /hmac_key is the public development literal/)
  end

  it "accepts the key derived from secret_key_base and a real explicit key" do
    config.account_handle = "pinned01"
    expect { verify }.not_to raise_error

    config.hmac_key = "a-real-key"
    expect { verify }.not_to raise_error
  end

  it "does nothing while assets precompile (SECRET_KEY_BASE_DUMMY)" do
    config.hmac_key = Partitia::Iam::Config::LEGACY_HMAC_KEY
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"

    expect { verify }.not_to raise_error
  ensure
    ENV.delete("SECRET_KEY_BASE_DUMMY")
  end

  it "refuses an unpinned account handle in a single-tenant app" do
    expect { verify }.to raise_error(Partitia::Iam::ConfigurationError, /no account_handle pinned/)
  end

  it "allows an unpinned account handle under partitia-tenanted" do
    expect { verify(tenanted: true) }.not_to raise_error
  end
end
