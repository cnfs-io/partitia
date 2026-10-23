require "rails_helper"

# The tenant console (ADR 0008: moved from partitia-tenanted, ERB until D9): thin
# CRUD over Partitia::Tenanted::Tenant, mounted with the engine at /console, in
# the host's layout, behind tenanted's platform console guard.
RSpec.describe "tenant console", type: :request do
  before { host! "example.com" } # the apex: the console is a platform-plane screen

  def allow_console!
    Partitia::Tenanted.platform_console_guard = -> { } # no render/redirect -> proceed
  end

  def create_tenant!(subdomain)
    Partitia::Tenanted::Tenant.create!(name: subdomain.capitalize, subdomain: subdomain, owner_email: "owner@#{subdomain}.test")
  end

  it "is denied until the app sets the platform console guard" do
    get "/console/tenants"

    expect(response).to have_http_status(:forbidden)
  end

  it "lists the tenants, in the host's layout" do
    allow_console!
    create_tenant!("acme")

    get "/console/tenants"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("<title>Tenants</title>", "Acme", "http://acme.example.com")
    expect(response.body).to include(%(<main class="container)) # the dummy's layout, not one of partitia-ui's
  end

  it "creates a tenant through tenanted's model (which provisions its database)" do
    allow_console!

    expect do
      post "/console/tenants", params: { tenant: { name: "NewCo", subdomain: "newco", owner_email: "o@newco.test" } }
    end.to change(Partitia::Tenanted::Tenant, :count).by(1)

    tenant = Partitia::Tenanted::Tenant.find_by!(subdomain: "newco")
    expect(response).to redirect_to("http://example.com/console/tenants/#{tenant.id}")
    expect(ApplicationRecord.tenant_exist?(tenant.handle)).to be(true)
  end

  it "shows, edits, updates and destroys a tenant" do
    allow_console!
    tenant = create_tenant!("acme")

    get "/console/tenants/#{tenant.id}"
    expect(response.body).to include(tenant.handle)

    get "/console/tenants/#{tenant.id}/edit"
    expect(response).to have_http_status(:ok)

    patch "/console/tenants/#{tenant.id}", params: { tenant: { name: "Acme Inc" } }
    expect(tenant.reload.name).to eq("Acme Inc")

    expect { delete "/console/tenants/#{tenant.id}" }.to change(Partitia::Tenanted::Tenant, :count).by(-1)
    expect(response).to redirect_to("http://example.com/console/tenants")
  end

  it "re-renders the form on invalid input" do
    allow_console!

    post "/console/tenants", params: { tenant: { name: "", subdomain: "", owner_email: "" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("prohibited this tenant from being saved")
  end

  describe "navigation" do
    let(:item) { Partitia::Support.navigation.items(:main, context: :platform).find { |i| i.id == :tenants } }

    it "registers in support's registry, in the platform context" do
      expect(item).to have_attributes(label: "partitia_ui.navigation.tenants", icon: "building", order: 10)
      expect(I18n.t(item.label)).to eq("Tenants")
    end

    it "resolves its path in a view" do
      allow_console!
      get "/console/tenants"

      expect(item.path_for(controller.view_context)).to eq("/console/tenants")
    end
  end
end
