# A space's reports: the documents of kind report in its store, written by its report routines (read only)
class ReportsController < DocumentsController
  private

  def kind = :reports

  def document_kind = Document::REPORT

  def documents = Records.documents(space).select(&:report?)
end
