# The reads the pages share, through ReadCache (a few seconds): a space's items (anfs-model's),
# questions and documents (the app's own models)
module Records
  # What a read or a write of anfs's records raises: the SDK's errors and anfs-model's
  ERRORS = [ Anfs::SDK::Error, Anfs::Model::Error ].freeze

  # An item's states and kinds, in the order the pages show them (dsm's; anfs-model has no list of them)
  ITEM_STATES = %w[draft ready done dropped].freeze
  ITEM_KINDS = %w[plan bug idea task].freeze

  module_function

  # to_a: a relation reads nothing until then, and the cache keeps the rows
  def items(space) = ReadCache.fetch([ "dsm.item.list", space ]) { Anfs::Model::Dsm::Item.where(space:).to_a }

  def questions(space, state = nil) = ReadCache.fetch([ "dsm.question.list", space, state ]) { Question.where(space:, state:) }

  def documents(space) = ReadCache.fetch([ "dsm.document.list", space ]) { Document.where(space:) }
end
