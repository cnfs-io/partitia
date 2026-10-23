require "rails_helper"

# The tenant console (ADR 0008: moved from partitia-tenanted, Phlex since D9): thin
# CRUD over Partitia::Tenanted::Tenant, mounted with the engine at /console, rendered
# in the host's layout (the dummy's is ERB, rendering Partitia::Ui::Shell), behind
# tenanted's platform console guard.
RSpec.describe "tenant console", type: :request do
  before { host! "example.com" } # the apex: the console is a platform-plane screen

  def allow_console!
    Partitia::Tenanted.platform_console_guard = -> { } # no render/redirect -> proceed
  end

  def create_tenant!(subdomain)
    Partitia::Tenanted::Tenant.create!(name: subdomain.capitalize, subdomain: subdomain, owner_email: "owner@#{subdomain}.test")
  end

  def page = Nokogiri::HTML(response.body)

  it "is denied until the app sets the platform console guard" do
    get "/console/tenants"

    expect(response).to have_http_status(:forbidden)
  end

  it "lists the tenants inside the host's layout and the shell" do
    allow_console!
    create_tenant!("acme")

    get "/console/tenants"

    expect(response).to have_http_status(:ok)
    expect(page.at("title").text).to eq("Tenants")
    expect(page.at("body > div [data-shell=brand]").text).to include("Dummy") # the shell, in the dummy's ERB layout
    row = page.at("tr#tenant_#{Partitia::Tenanted::Tenant.last.id}")
    expect(row.text).to include("Acme", "acme.example.com", "owner@acme.test")
    expect(row.at("a[href='http://acme.example.com']")).to be_present
  end

  it "marks its navigation item current, in the platform context" do
    allow_console!

    get "/console/tenants"

    link = page.at("nav[aria-label=Main] a[data-shell-nav=tenants]")
    expect(link["href"]).to eq("/console/tenants")
    expect(link["aria-current"]).to eq("page")
    expect(link.text).to eq("Tenants")
  end

  it "shows an empty state with no tenants" do
    allow_console!

    get "/console/tenants"

    expect(page.text).to include("No tenants yet")
    expect(page.at("a[href='/console/tenants/new']")).to be_present
  end

  it "creates a tenant through tenanted's model (which provisions its database), with a notice" do
    allow_console!

    get "/console/tenants/new"
    expect(page.at("form#tenant_form[action='/console/tenants'][method=post]")).to be_present

    expect do
      post "/console/tenants", params: { tenant: { name: "NewCo", subdomain: "newco", owner_email: "o@newco.test" } }
    end.to change(Partitia::Tenanted::Tenant, :count).by(1)

    tenant = Partitia::Tenanted::Tenant.find_by!(subdomain: "newco")
    expect(response).to redirect_to("http://example.com/console/tenants/#{tenant.id}")
    expect(ApplicationRecord.tenant_exist?(tenant.handle)).to be(true)

    follow_redirect!
    expect(page.at("#notice").text).to eq("Tenant was successfully created.")
    expect(page.at("#tenant_handle").text).to eq(tenant.handle)
  end

  it "shows, edits, updates and destroys a tenant" do
    allow_console!
    tenant = create_tenant!("acme")

    get "/console/tenants/#{tenant.id}"
    expect(page.at("#tenant_address a")["href"]).to eq("http://acme.example.com")
    expect(page.at("form[action='/console/tenants/#{tenant.id}'] input[name=_method]")["value"]).to eq("delete")

    get "/console/tenants/#{tenant.id}/edit"
    expect(response).to have_http_status(:ok)
    expect(page.at("input[name='tenant[name]']")["value"]).to eq("Acme")
    expect(page.at("form#tenant_form input[name=_method]")["value"]).to eq("patch")

    patch "/console/tenants/#{tenant.id}", params: { tenant: { name: "Acme Inc" } }
    expect(tenant.reload.name).to eq("Acme Inc")

    expect { delete "/console/tenants/#{tenant.id}" }.to change(Partitia::Tenanted::Tenant, :count).by(-1)
    expect(response).to redirect_to("http://example.com/console/tenants")
  end

  it "re-renders the form with the model's errors on invalid input (422, as Turbo expects)" do
    allow_console!

    post "/console/tenants", params: { tenant: { name: "", subdomain: "", owner_email: "" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(page.at("#error_explanation").text).to include("prohibited this tenant from being saved")
    expect(page.at("input[name='tenant[name]']")["aria-invalid"]).to eq("true")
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
