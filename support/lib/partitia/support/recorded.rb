# frozen_string_literal: true

require "active_support/concern"
require "active_support/core_ext/string/inflections"
require_relative "actor"

module Partitia
  module Support
    # A model's events on Rails.event (support D8), named `<engine>.<record>.<verb>`
    # (EventContext::NAME) from its class: Appwork::Crm::Deal announces "crm.deal.won",
    # Partitia::Iam::Principal "iam.principal.<verb>". The payload is the record's id and what
    # the caller adds; who and where are the event's context (EventContext), not the payload.
    #
    #   class Action < ApplicationRecord
    #     include Partitia::Support::Announced
    #     after_create_commit { announce(:captured) }   # "gtd.action.captured", id: 7
    #   end
    module Announced
      extend ActiveSupport::Concern

      class_methods do
        # The event name for `verb`: "crm.deal.won"
        def event_name(verb) = "#{Announced.engine_name(name)}.#{name.to_s.demodulize.underscore}.#{verb}"
      end

      # The engine's short name from a model's class name: its namespace's last segment
      # (Appwork::Crm::Deal => "crm", Lgat::Enrollment => "lgat"), "app" for a top-level model
      def self.engine_name(class_name)
        segments = class_name.to_s.split("::")
        segments.size > 1 ? segments[-2].underscore : "app"
      end

      private

      def announce(verb, **payload)
        ActiveSupport.event_reporter.notify(self.class.event_name(verb), id: id, **payload)
      end
    end

    # A record as the family keeps it (appwork re-review S12):
    #
    # - who made it and who last changed it: creator and updater (polymorphic, optional), from
    #   the request's actor (Current.actor). Its table has creator_type/_id and
    #   updater_type/_id;
    # - each change announced after commit: <engine>.<record>.created, .updated (changed:
    #   attribute names, never values, which may be personal data; none for a touch or a save
    #   that changed nothing) and .destroyed.
    #
    #   class Deal < ApplicationRecord
    #     include Partitia::Support::Recorded
    #   end
    module Recorded
      extend ActiveSupport::Concern
      include Announced

      UNANNOUNCED = %w[created_at updated_at creator_id creator_type updater_id updater_type].freeze

      included do
        belongs_to :creator, polymorphic: true, optional: true
        belongs_to :updater, polymorphic: true, optional: true

        before_create { self.creator ||= Current.actor }
        before_save(if: :has_changes_to_save?) { self.updater = Current.actor if Current.actor }

        after_create_commit { announce(:created) }
        after_update_commit(if: -> { announced_changes.any? }) { announce(:updated, changed: announced_changes) }
        after_destroy_commit { announce(:destroyed) }
      end

      def creator_label = Partitia::Support.label_for(creator)

      def updater_label = Partitia::Support.label_for(updater)

      private

      def announced_changes = saved_changes.keys - UNANNOUNCED
    end
  end
end
