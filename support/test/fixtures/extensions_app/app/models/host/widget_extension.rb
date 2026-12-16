module Host
  # A host's extension: adds only
  module WidgetExtension
    extend ActiveSupport::Concern

    included do
      has_many :host_notes, class_name: "Acme::Widget", foreign_key: :id
      scope :hosted, -> { all }
    end

    def host_label = "hosted #{label}"
  end
end
