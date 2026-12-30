# A question asked of the person about an item (dsm: items/<id>.qa.yml), answered on the item's page.
# The app's own model: anfs-model has none for it (its key is two parts, the record's and its own), so this reads
# dsm.question.list and answers with dsm.record.answer, through the engine's gateway (the
# grant is checked before a write). id is the question's within its item (Q1, Q2, ...), record_id the item's.
class Question
  include ActiveModel::API
  include ActiveModel::Attributes

  STATES = %w[open discuss answered withdrawn].freeze

  attribute :space, :string
  attribute :record_id, :string
  attribute :id, :string
  attribute :title, :string
  attribute :item_state, :string
  attribute :round, :integer
  attribute :prompt, :string
  attribute :kind, :string
  attribute :options
  attribute :state, :string
  attribute :value
  attribute :note, :string
  attribute :asked_by, :string
  attribute :asked_at, :datetime
  attribute :answered_by, :string
  attribute :answered_at, :datetime

  class << self
    def where(space:, item: nil, state: nil)
      rows = Partitia::Anfs.gateway.call("dsm.question.list", { "space" => space, "id" => item, "state" => state }.compact)
      Array(rows).map { new(**it.to_h.symbolize_keys.slice(*attribute_names.map(&:to_sym)), space:) }
    end

    def find(item, id, space:)
      where(space:, item:).find { it.id == id.to_s } ||
        raise(Anfs::Model::RecordNotFound, "no question #{id} of #{item} in #{space}")
    end
  end

  STATES.each { |name| define_method(:"#{name}?") { state == name } }

  # Answers it: bool true or false, select one of its options, multi a list of them (none: []),
  # text any; with a note. Committed by dsm
  def answer(value, note: nil)
    Partitia::Anfs.gateway.call("dsm.record.answer",
                                { "space" => space, "id" => record_id, "question" => id, "value" => wire(value), "note" => note }.compact)
  end

  private

  # A value as dsm answer takes it
  def wire(value) = value.is_a?(Array) ? (value.join(",").presence || "-") : value.to_s
end
