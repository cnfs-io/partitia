# A space's documents (dsm document: every kind, ?kind[]=adr its decisions) and one (its body as
# Markdown)
class DocumentsController < PlaceController
  def index
    list = DocumentList.new(documents, params)
    render Views::Documents::Index.new(place: current_place, list:, kind: kind)
  rescue *Records::ERRORS => e
    raise unless store_missing?(e)

    render Views::Documents::Index.new(place: current_place, list: DocumentList.new([], {}), kind:, missing: e)
  end

  def show
    document = Document.find(current_place.rest.join("/"), space:, kind: document_kind)
    render Views::Documents::Show.new(place: current_place, document:, kind:)
  end

  private

  def kind = :documents

  # The kind of document the page shows only (nil: any)
  def document_kind = nil

  def documents = Records.documents(space)
end
