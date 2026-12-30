require_relative "coverage"

ENV["RAILS_ENV"] = "test"
require_relative "dummy/config/environment"
# The test database follows the schema (ARCHITECTURE §10): rails/test_help maintains it
require "rails/test_help"
require "minitest/mock"
require "factory_bot_rails"
require "partitia/anfs/test_helper"

# Rails.root is test/dummy: FactoryBot reads the engine's published factories (paths["factories"],
# lib/partitia/anfs/factories) and the dummy host's own (test/factories)
FactoryBot.definition_file_paths = Partitia::Support.factory_paths(Partitia::Anfs::Engine) + [ File.expand_path("factories", __dir__) ]
FactoryBot.reload

Dir[File.expand_path("support/**/*.rb", __dir__)].sort.each { |file| require file }

class ActiveSupport::TestCase
  include FactoryBot::Syntax::Methods
  include Partitia::Anfs::TestHelper
  # The dummy's pages' small anfs (stub_fake_anfs)
  include FakeAnfs

  Fake = Partitia::Anfs::TestHelper::Fake

  # No test reaches a real anfs: a call no test stubbed fails loudly (the live test sets its own)
  setup do
    ReadCache.clear
    Partitia::Anfs.transport = Fake.new { |method, params, _| raise "unstubbed anfs call: #{method} #{params}" }
  end

  # The payloads of the notifications named +name+ published in the block
  def payloads_for(name)
    out = []
    callback = ->(_name, _start, _finish, _id, payload) { out << payload }
    ActiveSupport::Notifications.subscribed(callback, name) { yield }
    out
  end
end
