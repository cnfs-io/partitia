module Partitia
  module Anfs
    # A report rsm wrote into a space's docs store (reports/<date>-<entry>.md), read as the
    # document it is (dsm, type report). Writing one (rsm run) is not open to the toolkit API
    # yet (anfs-qprbt), so a report is read only.
    #
    #   Report.where(space: "anfs")                            dsm.doc.list --type report
    #   Report.find("reports/2026-12-15-tech.md", space: "anfs")
    class Report < Document
      TYPE = "report".freeze

      class << self
        private

        def default_filters = { type: TYPE }

        def type_matches?(type) = type == TYPE
      end
    end
  end
end
