if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    root File.expand_path("..", __dir__)
    add_filter %w[/spec/ /test/]
    track_files "{app,lib}/**/*.rb"
  end
end

ENV["RAILS_ENV"] = "test"
require_relative "dummy/config/environment"
ActiveRecord::Migration.maintain_test_schema!
require "rails/test_help"
require "minitest/mock"
require "factory_bot_rails"

FactoryBot.definition_file_paths = [ File.expand_path("factories", __dir__) ]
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
