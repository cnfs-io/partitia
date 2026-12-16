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
# Fresh checkouts (CI) have no test databases: create and load the global schema
ActiveRecord::Migration.maintain_test_schema!
require "rails/test_help"
require "minitest/mock"
# Plan 004 integration tests stub the IdP HTTP surface (reused OIDC harness).
# WebMock disables real net connections; Plan 001 tests make none.
require "webmock/minitest"

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |f| require f }
