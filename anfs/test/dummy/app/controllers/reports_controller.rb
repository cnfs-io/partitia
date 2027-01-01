# A space's reports: the documents of kind report rsm writes into its store (read only)
class ReportsController < DocumentsController
  private

  def kind = :reports

  def document_kind = Document::REPORT

  def documents = Records.documents(space).select(&:report?)
end
