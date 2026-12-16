require "test_helper"
require "tmpdir"

# ADR 0008: tenanted's system pages are plain HTML from i18n, with no layout, and
# the host replaces one with its own view at the same path.
class SystemPagesTest < ActionDispatch::IntegrationTest
  # A host view at `template`, ahead of every other view path for the test.
  def with_host_view(template, source)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "#{template}.html.erb")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, source)
      original = ActionController::Base.view_paths
      ActionController::Base.prepend_view_path(dir)
      yield
    ensure
      ActionController::Base.view_paths = original
    end
  end

  def assert_plain_page(body)
    assert body.start_with?("<!DOCTYPE html>")
    [ "<link", "<script", "stylesheet", "class=" ].each { |fragment| assert_not_includes body, fragment }
  end

  test "/tenant-unknown names the workspace from the not-found seam's flash, else the subdomain" do
    Partitia::Tenanted.tenant_not_found_handler = ->(name) do
      flash[:unknown_tenant] = name
      redirect_to tenant_unknown_path
    end

    get "/probe", headers: { "HOST" => "bogus.example.com" }
    follow_redirect!

    assert_response :not_found
    assert_plain_page(response.body)
    assert_includes response.body, "<title>We couldn&#39;t find that workspace</title>"
    assert_includes response.body, "There&#39;s no workspace at bogus yet."
    assert_includes response.body, %(<a href="http://example.com/">Go to the main site</a>)
  end

  test "/tenant-unknown answers a direct visit on the apex without a name" do
    get "/tenant-unknown", headers: { "HOST" => "example.com" }

    assert_response :not_found
    assert_includes response.body, "That workspace doesn&#39;t exist yet."
  end

  test "/tenant-unknown renders the host's view at partitia/tenanted/tenant_unknown, without a layout" do
    with_host_view("partitia/tenanted/tenant_unknown", "<p>host: <%= name %> / <%= title %></p>") do
      get "/tenant-unknown", headers: { "HOST" => "bogus.example.com" }
    end

    assert_response :not_found
    assert_equal "<p>host: bogus / We couldn&#39;t find that workspace</p>", response.body
  end

  test "the apex's no-sign-in 404 is a plain page saying where to sign in" do
    get "/auth/login", headers: { "HOST" => "example.com" }

    assert_response :not_found
    assert_plain_page(response.body)
    assert_includes response.body, "<h1>No workspace here</h1>"
    assert_includes response.body, "&lt;workspace&gt;.example.com"
  end

  test "the apex's no-sign-in 404 is plain text for a non-HTML client" do
    get "/auth/login", headers: { "HOST" => "example.com", "Accept" => "application/json" }

    assert_response :not_found
    assert_equal "text/plain", response.media_type
    assert_equal "Sign in at your workspace's address (<workspace>.example.com).", response.body
  end

  test "the apex's no-sign-in 404 renders the host's view at partitia/tenanted/no_workspace, without a layout" do
    with_host_view("partitia/tenanted/no_workspace", "<p>host apex: <%= message %></p>") do
      get "/auth/login", headers: { "HOST" => "example.com" }
    end

    assert_response :not_found
    assert response.body.start_with?("<p>host apex: Sign in at")
  end
end
