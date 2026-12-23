require "test_helper"

class Partitia::Anfs::ConfigTest < ActiveSupport::TestCase
  def config(**values) = Partitia::Anfs::Config.new(values)

  test "defaults: read, 15 s, the version checked, this machine's socket" do
    options = config.client_options

    assert_equal({ grant: "read", timeout: 15.0, version_check: true, socket: true }, options)
  end

  test "a url with a token file: the SDK reads the file, expanded" do
    options = config(url: "tcp://127.0.0.1:47100", token_file: "~/.local/state/anfs/rpc/token.read").client_options

    assert_equal "tcp://127.0.0.1:47100", options[:url]
    assert_equal File.expand_path("~/.local/state/anfs/rpc/token.read"), options[:token_file]
    refute options.key?(:socket)
    refute options.key?(:token)
  end

  test "a token wins over a token file" do
    options = config(url: "unix:///run/anfs/rpc.sock", token: "t", token_file: "/x").client_options

    assert_equal "t", options[:token]
    refute options.key?(:token_file)
  end

  test "the write grant" do
    assert_predicate config(grant: "write"), :write?
    refute_predicate config, :write?
    assert_equal "write", config(grant: :write).client_options[:grant]
  end

  test "an unknown grant fails as it loads" do
    error = assert_raises(Partitia::Anfs::ConfigurationError) { config(grant: "admin") }

    assert_match(/read or write/, error.message)
  end

  test "no exec: url: the engine starts no process (it would inherit the app's environment)" do
    assert_raises(Partitia::Anfs::ConfigurationError) { config(url: "exec:anfs") }
    assert_raises(Partitia::Anfs::ConfigurationError) { config(url: "http://127.0.0.1:47100") }
    assert_equal "unix:///run/user/1/anfs/rpc.sock", config(url: "unix:///run/user/1/anfs/rpc.sock").url
  end

  test "PARTITIA_ANFS_* over the defaults" do
    ENV["PARTITIA_ANFS_GRANT"] = "write"
    ENV["PARTITIA_ANFS_TIMEOUT"] = "3"

    assert_equal({ grant: "write", timeout: 3.0, version_check: true, socket: true }, Partitia::Anfs::Config.new.client_options)
  ensure
    ENV.delete("PARTITIA_ANFS_GRANT")
    ENV.delete("PARTITIA_ANFS_TIMEOUT")
  end

  test "a token of digits stays a String" do
    ENV["PARTITIA_ANFS_TOKEN"] = "0123"

    assert_equal "0123", Partitia::Anfs::Config.new.token
  ensure
    ENV.delete("PARTITIA_ANFS_TOKEN")
  end

  test "the client is built from the config when no transport is given" do
    Partitia::Anfs.reset!
    Partitia::Anfs.config.url = "tcp://127.0.0.1:1"
    Partitia::Anfs.config.token = "t"

    client = Partitia::Anfs.client

    assert_equal "tcp://127.0.0.1:1", client.url
  end
end
