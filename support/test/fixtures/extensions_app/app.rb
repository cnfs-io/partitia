# A Rails app for extensions_app_test.rb, run in its own process: boots with the extension
# registrations SCENARIO names, then prints what it sees as JSON (or the boot error).
require "json"
require "rails"
require "active_record/railtie"
require "active_job/railtie"
require "partitia/support"

ENV["DATABASE_URL"] = "sqlite3::memory:"
ENV["PARTITIA_REDACTION_ADDITIONAL_FIELDS"] = "ssn" if ENV["SCENARIO"] == "redaction"

class ExtensionsApp < Rails::Application
  config.root = __dir__
  config.logger = Logger.new(nil)
  config.secret_key_base = "x" * 64
  config.eager_load = Rails.env.production?
  config.enable_reloading = !Rails.env.production?
  config.active_support.deprecation = :silence
  config.log_tags = [ :request_id ]

  # The host's config/initializers/extensions.rb
  initializer "host.extensions" do
    case ENV.fetch("SCENARIO")
    when "ok" then Partitia::Support.extend_model "Acme::Widget", with: "Host::WidgetExtension"
    when "replacing" then Partitia::Support.extend_model "Acme::Widget", with: "Host::ReplacingExtension"
    when "unknown_model" then Partitia::Support.extend_model "Acme::Nope", with: "Host::WidgetExtension"
    when "unknown_module" then Partitia::Support.extend_model "Acme::Widget", with: "Host::Nope"
    when "no_point" then Partitia::Support.extend_model "Acme::Plain", with: "Host::WidgetExtension"
    end
  end
end

def seen = { id: Acme::Widget.object_id, extended: Acme::Widget.include?(Host::WidgetExtension),
             host_label: (Acme::Widget.allocate.host_label if Acme::Widget.method_defined?(:host_label)),
             association: !Acme::Widget.reflect_on_association(:host_notes).nil? }

begin
  ExtensionsApp.initialize!
rescue => e
  puts JSON.generate(error: e.class.name, message: e.message)
  exit
end

if ENV["SCENARIO"] == "redaction"
  payload = { id: 7, sub: "x", subdomain: "acme", user: { email: "a@b.c" }, ssn: "1" }
  reported = nil
  recorder = Object.new.tap { |r| r.define_singleton_method(:emit) { |event| reported = event[:payload] } }
  Rails.event.subscribe(recorder)
  Rails.event.notify("test.redaction.checked", **payload)
  request = ActionDispatch::Request.new(Rails.application.env_config.merge("QUERY_STRING" => "sub=x&ssn=1&q=y"))
  log_tags = Rails.application.config.log_tags.map { |tag| tag == Partitia::Support::Telemetry::LOG_TAG ? "trace" : tag }
  puts JSON.generate(event: reported, params: request.filtered_parameters, log_tags: log_tags)
  exit
end

before = seen
Rails.application.reloader.reload! if ENV["RELOAD"]
puts JSON.generate(before: before, after: seen)
