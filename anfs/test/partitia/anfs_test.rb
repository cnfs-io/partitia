require "test_helper"

class Partitia::AnfsTest < ActiveSupport::TestCase
  test "is a versioned engine that keeps partitia-support's engine contract" do
    assert_equal File.read(File.expand_path("../../../VERSION", __dir__)).strip, Partitia::Anfs::VERSION
    assert_includes Partitia::Support.engines, Partitia::Anfs::Engine
  end

  test "is headless: no routes, views or tables" do
    assert_empty Partitia::Anfs::Engine.routes.routes
    assert_empty Dir[Partitia::Anfs::Engine.root.join("app/views/**/*.*")]
    refute_path_exists Partitia::Anfs::Engine.root.join("db")
  end

  test "one client for every caller, over the transport given" do
    fake = stub_anfs
    client = Partitia::Anfs.client

    assert_same client, Partitia::Anfs.client
    assert_same fake, client.transport
    assert_equal "read", client.grant
  end

  test "the client is shared between threads" do
    stub_anfs
    clients = Array.new(4) { Thread.new { Partitia::Anfs.client } }.map(&:value)

    assert_equal 1, clients.uniq.size
  end

  test "reset! forgets the client and the transport" do
    stub_anfs
    client = Partitia::Anfs.client
    Partitia::Anfs.reset!

    assert_nil Partitia::Anfs.transport
    Partitia::Anfs.transport = Fake.new

    refute_same client, Partitia::Anfs.client
  end

  test "the client's grant is the config's" do
    stub_anfs(grant: "write")

    assert_equal "write", Partitia::Anfs.client.grant
    assert_predicate Partitia::Anfs, :write?
  end

  test "writable! refuses under the read grant, before any request" do
    fake = stub_anfs
    error = assert_raises(Partitia::Anfs::Refused) { Partitia::Anfs.writable!("dsm.item.update") }

    assert_match(/dsm.item.update needs the write grant/, error.message)
    assert_empty fake.asked
  end

  test "space! is the space given, else the config's, else an ArgumentError" do
    stub_anfs(space: "acme")

    assert_equal "beta", Partitia::Anfs.space!("beta")
    assert_equal "acme", Partitia::Anfs.space!(nil)
    Partitia::Anfs.config.space = nil
    assert_raises(ArgumentError) { Partitia::Anfs.space!(nil) }
  end

  test "maps its errors to HTTP statuses as ActiveRecord's are" do
    responses = Rails.application.config.action_dispatch.rescue_responses

    assert_equal :not_found, responses["Partitia::Anfs::NotFound"]
    assert_equal :forbidden, responses["Partitia::Anfs::Refused"]
    assert_equal :service_unavailable, responses["Partitia::Anfs::Unreachable"]
  end
end
