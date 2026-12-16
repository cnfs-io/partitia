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
ActiveRecord::Migration.maintain_test_schema!
require "rails/test_help"
require "minitest/mock"
require "factory_bot_rails"

FactoryBot.definition_file_paths = Partitia::Support.factory_paths(Partitia::Iam::Engine)
FactoryBot.reload

Dir[File.join(__dir__, "support", "**", "*.rb")].each { |f| require f }

class ActiveSupport::TestCase
  include FactoryBot::Syntax::Methods

  setup do
    Partitia::Iam.config.account_handle = nil
    Partitia::Iam.reset_minted_account_handle!
    Partitia::Iam::Current.reset
  end
end
