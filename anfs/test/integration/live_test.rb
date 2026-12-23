require "test_helper"
require "socket"

# Against this machine's anfs: its toolkit API (anfsd's, tcp://127.0.0.1:47100 on macOS) under
# the read grant, reads only; the token file is given to the SDK by its path, never read here.
# Runs only when the API is reachable; skipped in CI and with PARTITIA_ANFS_LIVE=0.
#
#   PARTITIA_ANFS_LIVE_URL, _TOKEN_FILE, _SPACE   another anfs, token file or space (anfs)
class Partitia::Anfs::LiveTest < ActiveSupport::TestCase
  URL = ENV.fetch("PARTITIA_ANFS_LIVE_URL", "tcp://127.0.0.1:47100")
  TOKEN_FILE = File.expand_path(ENV.fetch("PARTITIA_ANFS_LIVE_TOKEN_FILE", "~/.local/state/anfs/rpc/token.read"))
  SPACE = ENV.fetch("PARTITIA_ANFS_LIVE_SPACE", "anfs")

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

  test "spaces: the list, one shown, one not there" do
    spaces = Partitia::Anfs::Space.all

    assert_includes spaces.map(&:name), SPACE
    space = Partitia::Anfs::Space.find(SPACE)

    assert_predicate space, :installed?
    assert_predicate space.dir, :present?
    refute_empty space.repos
    assert_nil Partitia::Anfs::Space.find_by(name: "partitia-anfs-no-such-space")
  end

  test "items: a space's drafts, one shown with its body, one not there" do
    items = Partitia::Anfs::Space.new(name: SPACE).items(state: "draft")

    refute_empty items
    assert(items.all? { it.is_a?(Partitia::Anfs::Item) && it.draft? && it.space == SPACE })
    item = Partitia::Anfs::Item.find(items.first.id, space: SPACE)

    assert_equal items.first.title, item.title
    assert_predicate item.body, :present?
    assert_nil Partitia::Anfs::Item.find_by(id: "#{items.first.id.split('-').first}-zzzzz", space: SPACE)
  end

  test "questions: a space's, typed" do
    questions = Partitia::Anfs::Question.where(space: SPACE)

    assert(questions.all? { it.is_a?(Partitia::Anfs::Question) && it.item.present? && it.id.present? })
  end

  test "documents and reports" do
    documents = Partitia::Anfs::Document.where(space: SPACE)

    refute_empty documents
    reports = Partitia::Anfs::Report.where(space: SPACE)
    skip "no reports in #{SPACE}'s store" if reports.empty?

    assert(reports.all? { it.type == "report" })
    report = Partitia::Anfs::Report.find(reports.first.path, space: SPACE)

    assert_predicate report.body, :present?
    assert_equal reports.first.path, report.path
  end

  test "a write under the read grant is refused before it leaves" do
    assert_raises(Partitia::Anfs::Refused) { Partitia::Anfs::Item.create(space: SPACE, title: "never written") }
  end
end
