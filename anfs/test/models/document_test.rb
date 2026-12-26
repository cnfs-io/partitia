require "test_helper"

class Partitia::Anfs::DocumentTest < ActiveSupport::TestCase
  Document = Partitia::Anfs::Document
  Report = Partitia::Anfs::Report

  REPORT = { "path" => "reports/2026-12-15-tech.md", "type" => "report", "title" => "Report, technical",
             "date" => "2026-12-15", "updated" => "2026-12-18", "frozen" => false, "typed" => true,
             "url" => "https://ui/anfs/docs/reports/2026-12-15-tech.md" }.freeze
  ADR = { "path" => "adr/0001-x.md", "type" => "adr", "title" => "X", "status" => "accepted" }.freeze

  test "where: dsm.doc.list in the space, its filters" do
    fake = stub_anfs([ "dsm.doc.list", { "space" => "anfs", "type" => "adr" } ] => [ ADR ])
    doc = Document.where(space: "anfs", type: "adr").sole

    assert_equal "adr/0001-x.md", doc.path
    assert_equal "accepted", doc.status
    assert_equal "adr/0001-x.md", doc.to_param
    assert_equal [ "dsm.doc.list" ], fake.asked.map(&:method)
  end

  test "find: dsm.record.show, its body; the store's path kept" do
    stub_anfs([ "dsm.record.show", { "space" => "anfs", "ref" => "adr/0001-x.md" } ] =>
                ADR.merge("path" => "/home/u/spaces/anfs/docs/adr/0001-x.md", "body" => "# X\n"))
    doc = Document.find("adr/0001-x.md", space: "anfs")

    assert_equal "# X\n", doc.body
    assert_equal "adr/0001-x.md", doc.path
  end

  test "find of an item's id: NotFound" do
    stub_anfs([ "dsm.record.show", { "space" => "anfs", "ref" => "anfs-g61vs" } ] => { "id" => "anfs-g61vs", "kind" => "idea" })

    assert_raises(Partitia::Anfs::NotFound) { Document.find("anfs-g61vs", space: "anfs") }
  end

  test "find of a document not there: NotFound" do
    stub_anfs([ "dsm.record.show", { "space" => "anfs", "ref" => "notes/nope.md" } ] => Fake.failed("no document", exit: 1),
              [ "dsm.doc.list", { "space" => "anfs", "path" => "notes/nope.md" } ] => [])

    assert_nil Document.find_by(path: "notes/nope.md", space: "anfs")
  end

  test "reports: the documents of type report" do
    fake = stub_anfs([ "dsm.doc.list", { "space" => "anfs", "type" => "report" } ] => [ REPORT ])
    report = Report.where(space: "anfs").sole

    assert_instance_of Report, report
    assert_equal Date.new(2026, 12, 15), report.date
    refute report.frozen
    assert_equal({ "space" => "anfs", "type" => "report" }, fake.asked.first.params)
  end

  test "Report.find of another type: NotFound" do
    stub_anfs([ "dsm.record.show", { "space" => "anfs", "ref" => "adr/0001-x.md" } ] => ADR)

    assert_raises(Partitia::Anfs::NotFound) { Report.find("adr/0001-x.md", space: "anfs") }
  end

  test "Report.find" do
    stub_anfs([ "dsm.record.show", { "space" => "anfs", "ref" => REPORT["path"] } ] => REPORT.merge("body" => "# Report\n"))

    assert_equal "# Report\n", Report.find(REPORT["path"], space: "anfs").body
  end
end
