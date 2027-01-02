# A small anfs for the tests, answered in process by partitia-anfs's TestHelper (anfs-sdk's
# Transport::Fake): two organisations (acme with a root space and a sub-space, beta without a
# root), acme's items, questions and documents. stub_fake_anfs stubs it; a block given answers
# first (return nil to fall through), so a test changes one answer.
module FakeAnfs
  Fake = Partitia::Anfs::TestHelper::Fake

  SPACES = [
    { "space" => "acme", "status" => "ok", "dir" => "/spaces/acme", "coordinator" => "ok", "id" => "s1" },
    { "space" => "acme/marketing", "status" => "ok", "dir" => "/spaces/acme/marketing", "id" => "s2" },
    { "space" => "acme/old", "status" => "not installed" },
    { "space" => "beta/app", "status" => "partial", "dir" => "/spaces/beta/app", "id" => "s3" }
  ].freeze

  ITEMS = [
    { "id" => "acme-aaa01", "title" => "Ship the quote form", "kind" => "plan", "state" => "ready", "unit_id" => "sales",
      "priority" => 0, "created_at" => "2026-12-20" },
    { "id" => "acme-aaa02", "title" => "Fix the invoice total", "kind" => "bug", "state" => "draft", "unit_id" => "billing",
      "name" => "rounding", "blocked_by_ids" => [ "acme-aaa01" ], "priority" => 1, "created_at" => "2026-12-21", "needs" => "person", "needs_line" => "**Needs the person:** choose the rounding." },
    { "id" => "acme-aaa03", "title" => "An idea for onboarding", "kind" => "idea", "state" => "draft", "unit_id" => "sales",
      "created_at" => "2026-12-22" },
    { "id" => "acme-aaa04", "title" => "Old migration", "kind" => "task", "state" => "done", "unit_id" => "billing",
      "created_at" => "2026-11-01", "closed_at" => "2026-11-02" }
  ].freeze

  BODY = "# Fix the invoice total\n\nThe total is **off by a cent**.\n\n- [ ] round half up\n\n<script>alert(1)</script>\n".freeze

  QUESTIONS = [
    { "record_id" => "acme-aaa02", "record_type" => "items", "id" => "Q1", "title" => "Fix the invoice total", "item_state" => "draft", "round" => 1,
      "prompt" => "Round half up?", "kind" => "bool", "options" => [], "state" => "open", "asked_by" => "agent:claude",
      "asked_at" => "2026-12-21T10:00:00Z" },
    { "record_id" => "acme-aaa02", "record_type" => "items", "id" => "Q2", "title" => "Fix the invoice total", "item_state" => "draft", "round" => 1,
      "prompt" => "Which currency first?", "kind" => "select", "options" => %w[USD EUR], "state" => "open",
      "asked_at" => "2026-12-21T10:00:00Z" }
  ].freeze

  DOCUMENTS = [
    { "path" => "adr/0001-quotes.md", "kind" => "adr", "title" => "Quotes are documents", "unit_id" => "sales", "status" => "accepted",
      "updated" => "2026-12-10", "description" => "Why a quote is a document" },
    { "path" => "guides/billing.md", "kind" => "guide", "title" => "Billing, a walk", "unit_id" => "billing", "updated" => "2026-12-15" },
    { "path" => "reports/2026-12-20-weekly.md", "kind" => "report", "title" => "Weekly", "updated" => "2026-12-20" }
  ].freeze

  # The fake anfs, at grant (read unless given); block: a test's own answers first
  def stub_fake_anfs(grant: "read", &override)
    ReadCache.clear
    stub_anfs(grant:) do |method, params, streaming|
      found = override&.call(method, params, streaming)
      found.nil? ? FakeAnfs.answer(method, params) : found
    end
  end

  def self.store?(space) = %w[acme acme/marketing].include?(space)

  # What dsm says of a space without a store, as the API gives it: the reason, the hint, stderr whole
  def self.no_store(space)
    reason = "dsm: space #{space}: none of its repositories here is a document store (dsm store list)"
    hint = "wsm repo list #{space}"
    Fake.error(reason, code: 1, data: { "exit" => 1, "next" => hint, "stderr" => "warning: only in stderr\n#{reason}\nnext: #{hint}" })
  end

  def self.answer(method, params)
    space = params["space"]
    no_store = FakeAnfs.no_store(space)
    case method
    when "wsm.space.list" then SPACES
    when "wsm.space.show" then SPACES.find { it["space"] == space } || Fake.failed("no space #{space}", exit: 1)
    when "dsm.item.list"
      return no_store unless store?(space)

      params["id"] ? ITEMS.select { it["id"] == params["id"] } : ITEMS
    when "dsm.item.show"
      return no_store unless store?(space)

      item = ITEMS.find { it["id"] == params["ref"] }
      item ? item.merge("type" => "item", "body" => BODY) : Fake.failed("dsm: #{params['ref']}: no item or unit has that id", exit: 66)
    when "dsm.record.show"
      return no_store unless store?(space)

      doc = DOCUMENTS.find { it["path"] == params["ref"] }
      doc ? doc.merge("type" => "document", "body" => "# #{doc['title']}\n\nA document's body.\n") : Fake.failed("dsm: #{params['ref']}: no record or document has that id", exit: 66)
    when "dsm.question.list"
      return no_store unless store?(space)

      states = params["state"].to_s.split(",")
      QUESTIONS.select { (states.empty? || states.include?(it["state"])) && (params["id"].nil? || it["record_id"] == params["id"]) }
    when "dsm.document.list"
      return no_store unless store?(space)

      params["kind"] ? DOCUMENTS.select { it["kind"] == params["kind"] } : DOCUMENTS
    else
      Fake.error("not a toolkit tool: #{method}", code: -32_601)
    end
  end
end
