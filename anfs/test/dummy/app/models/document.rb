# A document of a space's docs store (dsm), of a kind: an adr, guide, note, report, ... The app's own model,
# from before anfs-model had one (Anfs::Model::Dsm::Document): it reads dsm.document.list and, for
# one with its body, dsm.record.show, through the engine's gateway. path is its path in the store (adr/0001-x.md).
class Document
  include ActiveModel::API
  include ActiveModel::Attributes

  REPORT = "report".freeze

  attribute :path, :string
  attribute :kind, :string
  attribute :title, :string
  attribute :description, :string
  attribute :status, :string
  attribute :unit_id, :string
  attribute :date, :date
  attribute :created_at, :date
  attribute :updated, :date
  attribute :item_ids, default: -> { [] }
  attribute :body, :string

  class << self
    def where(space:) = Partitia::Anfs.gateway.call("dsm.document.list", { "space" => space }).map { from(it) }

    # The document at path (of kind, when given), with its body; RecordNotFound when the store has none
    def find(path, space:, kind: nil)
      result = Partitia::Anfs.gateway.call("dsm.record.show", { "space" => space, "ref" => path })
      # show reads an item by the same ref; its path is the file's, the list's the store's
      from(result, path:).tap do |document|
        found = result.type == "document" && (kind.nil? || document.kind == kind)
        raise Anfs::Model::RecordNotFound, "no #{kind || 'document'} #{path} in #{space}" unless found
      end
    rescue Anfs::SDK::NotFound
      raise Anfs::Model::RecordNotFound, "no document #{path} in #{space}"
    end

    private

    def from(result, **extra) = new(**result.to_h.symbolize_keys.slice(*attribute_names.map(&:to_sym)), **extra)
  end

  def report? = kind == REPORT

  # The day it last changed, else its own date, else the day it was made
  def day = updated || date || created_at
end
