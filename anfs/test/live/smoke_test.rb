require "test_helper"
require "socket"

# Against this machine's anfs (its toolkit API, the read grant, the SDK's default socket): every
# page once, GETs only, nothing written. Skipped when the API does not answer on 127.0.0.1:47100
# (CI, another machine) and with ANFS_LIVE=0. ANFS_LIVE_SPACE names a space with a docs store.
class LiveSmokeTest < ActionDispatch::IntegrationTest
  SPACE = ENV.fetch("ANFS_LIVE_SPACE", "anfs/technical")
  ORG = SPACE.split("/").first

  setup do
    skip "ANFS_LIVE=0" if ENV["ANFS_LIVE"] == "0"
    skip "anfs's toolkit API does not answer on 127.0.0.1:47100" unless reachable?
    Partitia::Anfs.reset!
    Partitia::Anfs::Config.reset_instance!

    assert_equal "read", Partitia::Anfs.config.grant
  end

  test "an organisation, its space and an item, read from this machine's anfs" do
    get "/organizations"

    assert_response :success
    assert_select "[data-organization=?]", ORG

    get "/#{ORG}"

    assert_response :success
    assert_select "h1", ORG

    get "/#{SPACE}"

    assert_response :success
    get "/#{SPACE}/items"

    assert_response :success
    id = css_select("[data-item]").first&.attr("data-item")

    assert id, "no open item in #{SPACE}"

    get "/#{SPACE}/items/#{id}"

    assert_response :success
    assert_select "[data-body]"
  end

  test "the other lists and Home's panels" do
    %w[questions documents reports spaces].each do |resource|
      get "/#{SPACE}/#{resource}"

      assert_response :success, "/#{SPACE}/#{resource}"
    end
    %w[waiting questions reports].each do |panel|
      get "/panels/#{panel}", params: { at: "/#{SPACE}" }

      assert_response :success
      assert_select "turbo-frame#panel-#{panel}"
      assert_select "[data-failed]", false
    end
  end

  test "a document, and every space" do
    get "/#{SPACE}/documents"
    document = css_select("[data-document]").first&.attr("data-document")

    assert document, "no document in #{SPACE}"

    get "/#{SPACE}/documents/#{document}"

    assert_response :success
    assert_select "[data-body]"
    get "/admin/spaces"

    assert_response :success
  end

  # Question and Document take the attributes they know and drop the rest, so a field anfs renames
  # would only show as blank
  test "the fields the app's own models read are those anfs answers with" do
    { Question => "dsm.question.list", Document => "dsm.document.list" }.each do |model, method|
      row = Partitia::Anfs.gateway.call(method, { "space" => SPACE }).first

      assert row, "#{method}: nothing in #{SPACE}"
      assert_empty model.attribute_names - %w[space body] - row.to_h.keys.map(&:to_s), method
    end
  end

  test "a write under the read grant is refused before it reaches anfs" do
    post "/#{SPACE}/items/#{ORG}-zzzzz/state", params: { state: "done" }

    assert_response :see_other
    assert_match(/needs the write grant/, flash[:alert])
  end

  private

  def reachable?
    Socket.tcp("127.0.0.1", 47_100, connect_timeout: 1, &:close)
    true
  rescue SystemCallError, SocketError
    false
  end
end
