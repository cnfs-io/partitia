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

Dir[File.join(__dir__, "support", "**", "*.rb")].sort.each { |f| require f }

class ActiveSupport::TestCase
  include TenancyHelpers
end
