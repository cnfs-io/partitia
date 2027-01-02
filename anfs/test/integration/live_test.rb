require "test_helper"
require "socket"

# Against this machine's anfs: its toolkit API (anfsd's, tcp://127.0.0.1:47100 on macOS) under
# the read grant, reads only; the token file is given to the SDK by its path, never read here.
# Runs only when the API is reachable; skipped in CI and with PARTITIA_ANFS_LIVE=0.
#
#   PARTITIA_ANFS_LIVE_URL, _TOKEN_FILE, _SPACE   another anfs, token file or space (anfs/technical)
class Partitia::Anfs::LiveTest < ActiveSupport::TestCase
  URL = ENV.fetch("PARTITIA_ANFS_LIVE_URL", "tcp://127.0.0.1:47100")
  TOKEN_FILE = File.expand_path(ENV.fetch("PARTITIA_ANFS_LIVE_TOKEN_FILE", "~/.local/state/anfs/rpc/token.read"))
  SPACE = ENV.fetch("PARTITIA_ANFS_LIVE_SPACE", "anfs/technical")

  def self.unreachable
    return "PARTITIA_ANFS_LIVE=0" if ENV["PARTITIA_ANFS_LIVE"] == "0"
    return "CI" if ENV["CI"]
    return "no token file at #{TOKEN_FILE}" unless File.exist?(TOKEN_FILE)

    host, port = URL.delete_prefix("tcp://").split(":")
    Socket.tcp(host, Integer(port), connect_timeout: 0.5).close
    nil
  rescue SystemCallError, SocketError, IOError, ArgumentError => e
    "the toolkit API is not reachable at #{URL} (#{e.class})"
  end

  UNREACHABLE = unreachable

  setup do
    skip UNREACHABLE if UNREACHABLE
    Partitia::Anfs.reset!
    Partitia::Anfs.config.url = URL
    Partitia::Anfs.config.token_file = TOKEN_FILE
    Partitia::Anfs.config.grant = "read"
  end

  test "the anfs reached is of the SDK's line" do
    assert Anfs::SDK::Compatibility.compatible?(Anfs::SDK::SCHEMA_VERSION, Partitia::Anfs.client.server_version)
  end

  test "spaces: an organisation's, one found with its children, one not there" do
    spaces = Anfs::Space.where(organization: SPACE.split("/").first)

    assert_includes spaces.map(&:space), SPACE
    space = Anfs::Space.find(SPACE)

    assert_predicate space, :detailed?
    assert_predicate space.dir, :present?
    assert(space.children.all? { it.space.start_with?("#{SPACE}/") })
    refute Anfs::Space.exists?("partitia-anfs-no-such-space")
  end

  test "items: a space's drafts, one found with its body, one not there" do
    items = Anfs::Model::Wim::Item.where(space: SPACE, state: "draft").limit(5).to_a

    refute_empty items
    assert(items.all? { it.state == "draft" && it.scope == { "space" => SPACE } })
    item = Anfs::Model::Wim::Item.find(items.first.id, space: SPACE)

    assert_equal items.first.title, item.title
    assert_predicate item.body, :present?
    refute Anfs::Model::Wim::Item.exists?("#{items.first.id.split('-').first}-zzzzz", space: SPACE)
  end

  test "a write under the read grant is refused before it leaves" do
    assert_raises(Anfs::SDK::Refused) { Anfs::Model::Wim::Item.create(space: SPACE, title: "never written") }
  end
end
