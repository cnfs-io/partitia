if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    root File.expand_path("..", __dir__)
    skip "/test/"
    # And what loads from config/, db/ and lib/ (routes, rake tasks, migrations), as track_files had it
    cover "{app,lib}/**/*.rb", %r{\A(?:config|db|lib)/}
  end
end

ENV["RAILS_ENV"] = "test"

require_relative "dummy/config/environment"
require "rails/test_help"
require "minitest/mock"
# Enforces "no network": WebMock disables real connections; the OIDC harness
# stubs the IdP HTTP surface (test/support/oidc_helpers.rb).
require "webmock/minitest"

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |f| require f }

class ActiveSupport::TestCase
  include OidcHelpers

  # The broker's configuration + provider registry are process-level singletons;
  # reset them between tests so nothing leaks (order is randomized).
  setup do
    Partitia::Cognito.reset_configuration!
    Partitia::Cognito::Providers::Registry.clear!
    Rails.cache.clear
    ActionController::Base.cache_store.clear
  end

  # Collects the payloads of the notifications named +name+ published in the block.
  def payloads_for(name)
    out = []
    callback = ->(_name, _start, _finish, _id, payload) { out << payload }
    ActiveSupport::Notifications.subscribed(callback, name) { yield }
    out
  end
end
