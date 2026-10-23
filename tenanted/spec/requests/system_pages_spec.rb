require "rails_helper"
require "tmpdir"

# ADR 0008: tenanted's system pages are plain HTML from i18n, with no layout, and
# the host replaces one with its own view at the same path.
RSpec.describe "tenanted system pages", type: :request do
  # A host view at `template`, ahead of every other view path for the example.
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

  def expect_plain_page(body)
    expect(body).to start_with("<!DOCTYPE html>")
    expect(body).not_to include("<link", "<script", "stylesheet", "class=")
  end

  describe "/tenant-unknown" do
    it "names the workspace from the not-found seam's flash, else the subdomain" do
      Partitia::Tenanted.tenant_not_found_handler = ->(name) do
        flash[:unknown_tenant] = name
        redirect_to tenant_unknown_path
      end

      get "/probe", headers: { "HOST" => "bogus.example.com" }
      follow_redirect!

      expect(response).to have_http_status(:not_found)
      expect_plain_page(response.body)
      expect(response.body).to include("<title>We couldn&#39;t find that workspace</title>",
                                        "There&#39;s no workspace at bogus yet.",
                                        %(<a href="http://example.com/">Go to the main site</a>))
    end

    it "answers a direct visit on the apex without a name" do
      get "/tenant-unknown", headers: { "HOST" => "example.com" }

      expect(response).to have_http_status(:not_found)
      expect(response.body).to include("That workspace doesn&#39;t exist yet.")
    end

    it "renders the host's view at partitia/tenanted/tenant_unknown, without a layout" do
      with_host_view("partitia/tenanted/tenant_unknown", "<p>host: <%= name %> / <%= title %></p>") do
        get "/tenant-unknown", headers: { "HOST" => "bogus.example.com" }
      end

      expect(response).to have_http_status(:not_found)
      expect(response.body).to eq("<p>host: bogus / We couldn&#39;t find that workspace</p>")
    end
  end

  describe "the apex's no-sign-in 404 (/auth/login on the apex)" do
    it "is a plain page saying where to sign in" do
      get "/auth/login", headers: { "HOST" => "example.com" }

      expect(response).to have_http_status(:not_found)
      expect_plain_page(response.body)
      expect(response.body).to include("<h1>No workspace here</h1>", "&lt;workspace&gt;.example.com")
    end

    it "is plain text for a non-HTML client" do
      get "/auth/login", headers: { "HOST" => "example.com", "Accept" => "application/json" }

      expect(response).to have_http_status(:not_found)
      expect(response.media_type).to eq("text/plain")
      expect(response.body).to eq("Sign in at your workspace's address (<workspace>.example.com).")
    end

    it "renders the host's view at partitia/tenanted/no_workspace, without a layout" do
      with_host_view("partitia/tenanted/no_workspace", "<p>host apex: <%= message %></p>") do
        get "/auth/login", headers: { "HOST" => "example.com" }
      end

      expect(response).to have_http_status(:not_found)
      expect(response.body).to start_with("<p>host apex: Sign in at")
    end
  end
end
