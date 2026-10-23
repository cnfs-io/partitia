module Partitia
  module Support
    # The feature-flag seam. Engines ask; the app decides how:
    #
    #   Partitia::Support.feature?(:new_billing, actor: current_user)
    #
    # True unless the app sets a resolver, typically to flipper:
    #
    #   # config/initializers/flipper.rb
    #   Partitia::Support.feature_resolver = ->(name, actor) { Flipper.enabled?(name, actor) }
    #
    # An actor is nil, anything responding to #flipper_id, or a URN string; the
    # resolver always gets nil or an object responding to #flipper_id (a URN string is
    # wrapped in a FeatureActor), so it can hand the actor straight to flipper.
    module Features
      FeatureActor = Struct.new(:flipper_id) do
        def to_s = flipper_id
      end

      def self.actor_for(actor)
        case actor
        when nil then nil
        when String
          raise ArgumentError, "a feature actor string must be a URN (urn:...), got #{actor.inspect}" unless actor.start_with?("urn:")

          FeatureActor.new(actor)
        else
          return actor if actor.respond_to?(:flipper_id)

          raise ArgumentError, "a feature actor responds to #flipper_id or is a URN string, got #{actor.class}"
        end
      end
    end

    class << self
      # A callable (name, actor) -> truthy, or nil: every feature is on.
      attr_reader :feature_resolver

      def feature_resolver=(resolver)
        raise ArgumentError, "feature_resolver must respond to #call" unless resolver.nil? || resolver.respond_to?(:call)

        @feature_resolver = resolver
      end

      def feature?(name, actor: nil)
        actor = Features.actor_for(actor)
        return true if feature_resolver.nil?

        feature_resolver.call(name.to_sym, actor) ? true : false
      end
    end
  end
end
