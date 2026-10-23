# The first sign-in (D6). Prints, on stdout, ROOT=claimed or ROOT=unclaimed,
# LINK_TOKEN=<token> and LOGIN_URL=<app URL><cognito mount>/login?link_token=<token>: sign in
# once as root there (single use, 7 days; each run issues a new one). The token (and so the
# URL) is a secret: don't paste it anywhere shared.
#
# The app URL is the one the browser uses: URL=http://host:port (cnfs bootstrap sets it from
# CNFS_HOST), else http://localhost:3000, or http://<TENANT>.localhost:3000 in a multi-tenant
# app. TENANT=platform has no address of its own: LOGIN_URL only with URL.
namespace :partitia do
  namespace :iam do
    desc "First sign-in: the root principal's bootstrap link token while root is unclaimed " \
         "(TENANT=<subdomain> or TENANT=platform with partitia-tenanted; OWNER_EMAIL seeds a single-tenant root)"
    task bootstrap: :environment do
      app = Rails.application.class.module_parent_name
      # cognito's mount, by its engine's route name (iam names no cognito constant)
      mount = Rails.application.routes.named_routes["partitia_cognito"]&.path&.spec.to_s.chomp("/").presence || "/auth"
      login_url = lambda do |token, subdomain|
        base = ENV["URL"].presence&.chomp("/")
        base ||= "http://#{subdomain ? "#{subdomain}." : ''}localhost:3000" unless subdomain == :platform
        "#{base}#{mount}/login?link_token=#{token}" if base
      end
      bootstrap = lambda do |name, where, subdomain = nil|
        owner = ENV["OWNER_EMAIL"].presence || "owner@#{app.underscore.dasherize}.test"
        result = Partitia::Iam::Bootstrap.call(name: name, owner_email: owner)
        if result.claimed?
          puts "ROOT=claimed"
          warn "partitia:iam:bootstrap: root (#{result.root.email}) in #{where} is claimed: it signs in " \
               "with no token. Locked out: Partitia::Iam::RootRecovery.reset! in that database."
        else
          puts "ROOT=unclaimed", "LINK_TOKEN=#{result.token}"
          url = login_url.call(result.token, subdomain)
          puts "LOGIN_URL=#{url}" if url
          warn "partitia:iam:bootstrap: root (#{result.root.email}) in #{where} is unclaimed. Sign in once " \
               "at LOGIN_URL (<app URL>#{mount}/login?link_token=<LINK_TOKEN>; URL=http://host:port when the " \
               "browser uses another address): single use, valid 7 days; the identity you sign in with becomes root."
        end
      end

      if defined?(Partitia::Tenanted)
        subdomain = ENV["TENANT"].to_s
        abort "partitia:iam:bootstrap: a multi-tenant app: TENANT=<subdomain> (or TENANT=platform)" if subdomain.empty?
        if subdomain == Partitia::Tenanted::RESERVED_HANDLE
          Partitia::Tenanted.with_platform do
            bootstrap.call("Platform", "the platform database", :platform)
          end
        else
          tenant = Partitia::Tenanted::Tenant.find_by(subdomain: subdomain) or
            abort "partitia:iam:bootstrap: no tenant #{subdomain.inspect}"
          ::ApplicationRecord.with_tenant(tenant.handle) { bootstrap.call(tenant.name, "tenant #{subdomain}", subdomain) }
        end
      else
        bootstrap.call(app, "the app's database")
      end
    end
  end
end
