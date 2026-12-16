ENV["RAILS_ENV"] ||= "test"

require "spec_helper"
require_relative "dummy/config/environment"

require "rspec/rails"
# Enforces "no network": WebMock disables real connections; the OIDC harness
# stubs the IdP HTTP surface (spec/support/oidc_helpers.rb).
require "webmock/rspec"

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |f| require f }

RSpec.configure do |config|
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!

  # The broker's configuration + provider registry are process-level singletons;
  # reset them between examples so nothing leaks (order is randomized).
  config.before do
    Partitia::Cognito.reset_configuration!
    Partitia::Cognito::Providers::Registry.clear!
    Rails.cache.clear
    ActionController::Base.cache_store.clear
  end
end
