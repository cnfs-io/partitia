require "rails_helper"

RSpec.describe Partitia::Cognito::Providers::Oidc do
  subject(:provider) { oidc_provider }

  before { stub_oidc_discovery }

  describe "#verify" do
    it "returns an Assertion with the expected fields for a valid token" do
      assertion = provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)

      expect(assertion).to be_a(Partitia::Cognito::Assertion)
      expect(assertion.issuer).to eq(OidcHelpers::ISSUER)
      expect(assertion.subject).to eq("idp-sub-1")
      expect(assertion.email).to eq("user@example.com")
      expect(assertion.email_verified).to be(true)
      expect(assertion.name).to eq("Test User")
      expect(assertion.claims["aud"]).to eq(OidcHelpers::CLIENT_ID)
    end

    it "rejects a bad signature (token signed by a different key)" do
      other_key = OpenSSL::PKey::RSA.generate(2048)
      token = id_token(key: other_key)
      expect { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "rejects an expired token" do
      token = id_token(exp: Time.now.to_i - 60)
      expect { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "rejects a wrong issuer" do
      token = id_token(iss: "https://evil.example")
      expect { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "matches the issuer exactly as configured, trailing slash and all (Authentik's)" do
      slashed = oidc_provider(issuer: "#{OidcHelpers::ISSUER}/")
      token = id_token(iss: "#{OidcHelpers::ISSUER}/")
      expect(slashed.verify(id_token: token, nonce: OidcHelpers::NONCE).issuer).to eq("#{OidcHelpers::ISSUER}/")

      expect { slashed.verify(id_token: id_token, nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "rejects a wrong audience" do
      token = id_token(aud: "someone-else")
      expect { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "rejects a mismatched nonce" do
      expect { provider.verify(id_token: id_token, nonce: "different-nonce") }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "rejects a missing nonce claim" do
      token = id_token(nonce: nil)
      expect { provider.verify(id_token: token, nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "rejects a malformed token" do
      expect { provider.verify(id_token: "not.a.jwt", nonce: OidcHelpers::NONCE) }
        .to raise_error(Partitia::Cognito::Providers::VerificationError)
    end

    it "refetches the JWKS when the kid is unknown, then verifies" do
      # First JWKS response lacks the signing kid; the second (after refetch) has it.
      empty = { "keys" => [] }
      stub_request(:get, "#{OidcHelpers::ISSUER}/jwks")
        .to_return(
          { status: 200, headers: { "Content-Type" => "application/json" }, body: empty.to_json },
          { status: 200, headers: { "Content-Type" => "application/json" }, body: jwks.to_json }
        )

      assertion = provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
      expect(assertion.subject).to eq("idp-sub-1")
    end
  end

  describe "#authorization_url" do
    it "builds an auth-code + PKCE (S256) URL with state and nonce" do
      url = provider.authorization_url(
        redirect_uri: "https://host/auth/callback",
        state: "st", nonce: "no", code_challenge: "cc"
      )
      query = Rack::Utils.parse_query(URI(url).query)

      expect(url).to start_with("#{OidcHelpers::ISSUER}/authorize")
      expect(query).to include(
        "response_type" => "code",
        "client_id" => OidcHelpers::CLIENT_ID,
        "state" => "st",
        "nonce" => "no",
        "code_challenge" => "cc",
        "code_challenge_method" => "S256"
      )
    end
  end

  describe "HTTP to the IdP" do
    it "sets the configured open and read timeouts on every call" do
      expect(Net::HTTP).to receive(:start)
        .with("idp.example", 443, hash_including(use_ssl: true, open_timeout: 3.0, read_timeout: 5.0))
        .twice.and_call_original

      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE) # discovery + JWKS
    end

    it "takes the timeouts from the provider's arguments" do
      custom = Partitia::Cognito::Providers::Oidc.new(issuer: OidcHelpers::ISSUER, client_id: OidcHelpers::CLIENT_ID,
                                                       open_timeout: 1, read_timeout: 2)
      expect(Net::HTTP).to receive(:start)
        .with("idp.example", 443, hash_including(open_timeout: 1.0, read_timeout: 2.0)).and_call_original

      custom.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
    end

    it "posts the token request as a form" do
      stub = stub_token_endpoint(id_token: "t").with(body: hash_including("code" => "abc", "code_verifier" => "v"))

      expect(provider.exchange_code(code: "abc", redirect_uri: "https://h/cb", code_verifier: "v"))
        .to include("id_token" => "t")
      expect(stub).to have_been_requested
    end

    { "an open timeout" => Net::OpenTimeout, "a read timeout" => Net::ReadTimeout }.each do |what, error|
      it "maps #{what} to UnavailableError" do
        stub_request(:get, "#{OidcHelpers::ISSUER}/.well-known/openid-configuration").to_raise(error)

        expect do
          provider.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
        end.to raise_error(Partitia::Cognito::Providers::UnavailableError, /idp\.example unreachable \(#{error}\)/)
      end
    end
  end

  describe "discovery and JWKS cache" do
    include ActiveSupport::Testing::TimeHelpers

    let(:discovery_url) { "#{OidcHelpers::ISSUER}/.well-known/openid-configuration" }

    def authorize(with = provider)
      with.authorization_url(redirect_uri: "https://h/cb", state: "s", nonce: "n", code_challenge: "c")
    end

    it "shares discovery across provider instances (Rails.cache), then refetches after discovery_ttl" do
      authorize
      authorize(oidc_provider)
      expect(a_request(:get, discovery_url)).to have_been_made.once

      travel(3601.seconds) { authorize }
      expect(a_request(:get, discovery_url)).to have_been_made.twice
    end

    it "honours a configured discovery_ttl" do
      short = Partitia::Cognito::Providers::Oidc.new(issuer: OidcHelpers::ISSUER, client_id: OidcHelpers::CLIENT_ID,
                                                      discovery_ttl: 60)
      authorize(short)
      travel(61.seconds) { authorize(short) }

      expect(a_request(:get, discovery_url)).to have_been_made.twice
    end

    it "caches the JWKS, and refetches it at once on an unknown kid" do
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
      provider.verify(id_token: id_token, nonce: OidcHelpers::NONCE)
      expect(a_request(:get, "#{OidcHelpers::ISSUER}/jwks")).to have_been_made.once

      rotated = OpenSSL::PKey::RSA.generate(2048)
      stub_request(:get, "#{OidcHelpers::ISSUER}/jwks")
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: jwks(key: rotated, kid: "rotated").to_json)

      assertion = provider.verify(id_token: id_token(key: rotated, kid: "rotated"), nonce: OidcHelpers::NONCE)
      expect(assertion.subject).to eq("idp-sub-1")
    end
  end
end
