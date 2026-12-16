module Acme
  # An engine model: a host may extend it
  class Widget < ActiveRecord::Base
    has_many :parts, class_name: "Acme::Widget", foreign_key: :id
    scope :recent, -> { order(id: :desc) }

    def label = "widget"

    extension_point
  end
end
