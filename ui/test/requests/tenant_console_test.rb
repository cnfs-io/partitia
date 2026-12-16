require "test_helper"

# The tenant console (ADR 0008: moved from partitia-tenanted, Phlex since D9): thin
# CRUD over Partitia::Tenanted::Tenant, mounted with the engine at /console, rendered
# in the host's layout (the dummy's is ERB, rendering Partitia::Ui::Shell), behind
# tenanted's platform console guard.
class TenantConsoleTest < ActionDispatch::IntegrationTest
  setup { host! "example.com" } # the apex: the console is a platform-plane screen

  def allow_console!
    Partitia::Tenanted.platform_console_guard = -> { } # no render/redirect -> proceed
  end

  def create_tenant!(subdomain)
    Partitia::Tenanted::Tenant.create!(name: subdomain.capitalize, subdomain: subdomain, owner_email: "owner@#{subdomain}.test")
  end

  def page = Nokogiri::HTML(response.body)

  def nav_item = Partitia::Support.navigation.items(:main, context: :platform).find { |i| i.id == :tenants }

  test "is denied until the app sets the platform console guard" do
    get "/console/tenants"

    assert_response :forbidden
  end

  test "lists the tenants inside the host's layout and the shell" do
    allow_console!
    create_tenant!("acme")

    get "/console/tenants"

    assert_response :ok
    assert_equal "Tenants", page.at("title").text
    assert_includes page.at("body > div [data-shell=brand]").text, "Dummy" # the shell, in the dummy's ERB layout
    row = page.at("tr#tenant_#{Partitia::Tenanted::Tenant.last.id}")

    [ "Acme", "acme.example.com", "owner@acme.test" ].each { |text| assert_includes row.text, text }
    assert row.at("a[href='http://acme.example.com']")
  end

  test "marks its navigation item current, in the platform context" do
    allow_console!

    get "/console/tenants"

    link = page.at("nav[aria-label=Main] a[data-shell-nav=tenants]")

    assert_equal "/console/tenants", link["href"]
    assert_equal "page", link["aria-current"]
    assert_equal "Tenants", link.text
  end

  test "shows an empty state with no tenants" do
    allow_console!

    get "/console/tenants"

    assert_includes page.text, "No tenants yet"
    assert page.at("a[href='/console/tenants/new']")
  end

  test "creates a tenant through tenanted's model (which provisions its database), with a notice" do
    allow_console!

    get "/console/tenants/new"

    assert page.at("form#tenant_form[action='/console/tenants'][method=post]")

    assert_difference -> { Partitia::Tenanted::Tenant.count }, 1 do
      post "/console/tenants", params: { tenant: { name: "NewCo", subdomain: "newco", owner_email: "o@newco.test" } }
    end

    tenant = Partitia::Tenanted::Tenant.find_by!(subdomain: "newco")

    assert_redirected_to "http://example.com/console/tenants/#{tenant.id}"
    assert ApplicationRecord.tenant_exist?(tenant.handle)

    follow_redirect!

    assert_equal "Tenant was successfully created.", page.at("#notice").text
    assert_equal tenant.handle, page.at("#tenant_handle").text
  end

  test "shows, edits, updates and destroys a tenant" do
    allow_console!
    tenant = create_tenant!("acme")

    get "/console/tenants/#{tenant.id}"

    assert_equal "http://acme.example.com", page.at("#tenant_address a")["href"]
    assert_equal "delete", page.at("form[action='/console/tenants/#{tenant.id}'] input[name=_method]")["value"]

    get "/console/tenants/#{tenant.id}/edit"

    assert_response :ok
    assert_equal "Acme", page.at("input[name='tenant[name]']")["value"]
    assert_equal "patch", page.at("form#tenant_form input[name=_method]")["value"]

    patch "/console/tenants/#{tenant.id}", params: { tenant: { name: "Acme Inc" } }

    assert_equal "Acme Inc", tenant.reload.name

    assert_difference -> { Partitia::Tenanted::Tenant.count }, -1 do
      delete "/console/tenants/#{tenant.id}"
    end
    assert_redirected_to "http://example.com/console/tenants"
  end

  test "re-renders the form with the model's errors on invalid input (422, as Turbo expects)" do
    allow_console!

    post "/console/tenants", params: { tenant: { name: "", subdomain: "", owner_email: "" } }

    assert_response :unprocessable_content
    assert_includes page.at("#error_explanation").text, "prohibited this tenant from being saved"
    assert_equal "true", page.at("input[name='tenant[name]']")["aria-invalid"]
  end

  test "navigation registers in support's registry, in the platform context" do
    assert_equal [ "partitia_ui.navigation.tenants", "building", 10 ], [ nav_item.label, nav_item.icon, nav_item.order ]
    assert_equal "Tenants", I18n.t(nav_item.label)
  end

  test "navigation resolves its path in a view" do
    allow_console!
    get "/console/tenants"

    assert_equal "/console/tenants", nav_item.path_for(controller.view_context)
  end
end
