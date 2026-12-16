if ENV["COVERAGE"]
  require "simplecov"
  SimpleCov.start do
    skip "/test/"
    cover "lib/**/*.rb"
  end
end

# Rails-free, like the gem's charter: ActiveSupport::TestCase without booting Rails.
require "active_support"
require "active_support/test_case"
require "minitest/autorun" # not active_support/testing/autorun: it loads the rails plugin
require "minitest/mock"
require "partitia/support"

# Rails-free, like the gem's charter: railties' Minitest plugin (minitest/rails_plugin)
# loads rails/test_unit/runner and so defines `Rails`, so load every plugin but that one.
Minitest.singleton_class.prepend(Module.new do
  def load_plugins
    Gem.find_files("minitest/*_plugin.rb").uniq { |path| File.basename(path) }.each do |path|
      name = File.basename(path, "_plugin.rb")
      next if name == "rails" || extensions.include?(name)

      require path
      extensions << name
    end
  end
end)

Dir[File.join(__dir__, "support", "**", "*.rb")].sort.each { |file| require file }

class ActiveSupport::TestCase
  include ConstStubbing
  include EnvHelper

  # Logging keeps process-global state (backend, level registry). Reset before
  # every test so ordering never leaks configuration between tests.
  setup do
    Partitia::Support::Logging.reset!
    OtelSpanCapture.reset!
  end

  # Telemetry's bridge keeps process-global subscriptions: detach them after every test
  teardown { Partitia::Support::Telemetry.uninstall! }
end
