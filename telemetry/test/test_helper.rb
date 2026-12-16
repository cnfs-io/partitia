if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    add_filter "/test/"
    track_files "lib/**/*.rb"
  end
end

# The library first: railties' Minitest plugin defines a bare `Rails` module that
# anyway_config, loaded by partitia-support, would take for a Rails app.
require "partitia/telemetry"

require "active_support"
require "active_support/test_case"
require "active_support/testing/autorun"
require "minitest/mock"

Dir[File.join(__dir__, "support", "**", "*.rb")].sort.each { |file| require file }

class ActiveSupport::TestCase
  include EnvHelper
  include ConstHelper

  # The bridge keeps process-global subscription state. Detach after every test
  # so a test that installs the bridge never leaks subscribers into the next.
  teardown { Partitia::Telemetry.uninstall! }
end
