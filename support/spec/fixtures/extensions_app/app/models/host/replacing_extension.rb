module Host
  # A host's extension that would replace the engine's scope
  module ReplacingExtension
    extend ActiveSupport::Concern

    included do
      scope :recent, -> { all }
    end
  end
end
