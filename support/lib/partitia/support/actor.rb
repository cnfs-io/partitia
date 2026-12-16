# frozen_string_literal: true

require "active_support/concern"
require "active_support/current_attributes"
require "active_support/core_ext/object/blank"

module Partitia
  module Support
    # Who a request acts as (the actor: the signed-in principal, or whatever the app says), set
    # once by the app and read by every engine (appwork re-review S2). The app wires it in one
    # initializer; an app whose base controller defines current_user (partitia-iam's
    # Authenticatable does) needs nothing:
    #
    #   Partitia::Support.current_actor = ->(controller) { Partitia::Iam::Current.user }
    #   Partitia::Support.sign_in_path  = ->(controller_or_view) { controller_or_view.partitia_cognito.login_path }
    #   Partitia::Support.actor_label   = ->(actor) { actor.email }
    #
    # Engines' controllers inherit Partitia::Support.parent_controller and include
    # ActsForPrincipal (current_actor, require_principal); their models read Current.actor
    # (Recorded). partitia-ui's shell reads the same seams.
    DEFAULT_CURRENT_ACTOR = lambda do |controller|
      controller.send(:current_user) if controller.respond_to?(:current_user, true)
    end

    # An actor's name, else its email, else to_s
    DEFAULT_ACTOR_LABEL = lambda do |actor|
      %i[name email].each do |attr|
        value = actor.public_send(attr) if actor.respond_to?(attr)
        return value.to_s if value.present?
      end
      actor.to_s
    end

    ACTOR_SEAMS = %i[current_actor sign_in_path actor_label].freeze

    # The request's actor, for models (Recorded's creator and updater) and anything else below
    # the controller. Set by ActsForPrincipal; nil outside a request (the console, a job, seeds:
    # set it there with Current.set(actor: ...) { ... }).
    class Current < ActiveSupport::CurrentAttributes
      attribute :actor
    end

    class << self
      ACTOR_SEAMS.each do |seam|
        define_method(:"#{seam}=") do |callable|
          raise ArgumentError, "Partitia::Support.#{seam} must respond to #call" unless callable.nil? || callable.respond_to?(:call)

          instance_variable_set(:"@#{seam}", callable)
        end
      end

      # Callable (controller) -> the actor, or nil (signed out). Default: the controller's
      # current_user.
      def current_actor = @current_actor || DEFAULT_CURRENT_ACTOR

      # Callable (a controller or a view) -> where a signed-out visitor signs in, or nil (no
      # link). Default: none.
      attr_reader :sign_in_path

      # Callable (actor) -> how screens name it. Default: DEFAULT_ACTOR_LABEL.
      def actor_label = @actor_label || DEFAULT_ACTOR_LABEL

      # The base controller of engines' controllers (a string, constantized when they load):
      # their screens render in its layout and run its filters
      attr_writer :parent_controller

      def parent_controller = @parent_controller || "::ApplicationController"

      # The actor for a controller or a view (a navigation item's visible_if gets the view), or
      # nil. A controller with ActsForPrincipal answers with its own (memoized, and any
      # engine-specific override).
      def actor_for(controller_or_view)
        controller = controller_or_view.respond_to?(:controller) ? controller_or_view.controller : controller_or_view
        return controller.send(:current_actor) if controller.is_a?(ActsForPrincipal)

        current_actor.call(controller)
      end

      # How screens name an actor (actor_label), nil for none
      def label_for(actor) = actor.nil? ? nil : actor_label.call(actor).to_s

      # The actor seams back to their defaults (specs)
      def reset_actor!
        ACTOR_SEAMS.each { |seam| instance_variable_set(:"@#{seam}", nil) }
        @parent_controller = nil
      end
    end

    # An engine's controllers act for the request's actor:
    #
    #   class ApplicationController < Partitia::Support.parent_controller.constantize
    #     include Partitia::Support::ActsForPrincipal
    #     before_action :require_principal
    #   end
    #
    # current_actor (a helper too) memoizes Partitia::Support.current_actor and sets
    # Current.actor. require_principal renders partitia-ui's sign-in card (401) when there is
    # none: Partitia::Ui::Views::SignInRequired, or a bare 401 without partitia-ui. An engine
    # narrows who counts (acting_principal?) and titles the card (sign_in_page_title).
    #
    # An app overrides an engine's seams on its controller (in to_prepare: the class reloads):
    #
    #   Rails.application.config.to_prepare do
    #     Appwork::Gtd::ApplicationController.actor_seam = ->(controller) { controller.current_owner }
    #   end
    module ActsForPrincipal
      extend ActiveSupport::Concern

      included do
        # Callables overriding Partitia::Support.current_actor and .sign_in_path for this
        # controller and its subclasses (nil: the app's)
        class_attribute :actor_seam, :sign_in_path_seam, instance_accessor: false
        helper_method :current_actor if respond_to?(:helper_method)
      end

      private

      # The actor this request acts as, or nil; Current.actor too
      def current_actor
        return @partitia_current_actor if defined?(@partitia_current_actor)

        actor = (self.class.actor_seam || Partitia::Support.current_actor).call(self)
        Current.actor = actor
        @partitia_current_actor = actor
      end

      # A before_action: the sign-in card (401) unless the request acts for a principal
      def require_principal
        render_sign_in_required unless acting_principal?(current_actor)
      end

      # Whether `actor` may use the engine (an engine narrows it: chatter wants a Participant)
      def acting_principal?(actor) = actor.present?

      # Where a signed-out visitor signs in, or nil
      def principal_sign_in_path = (self.class.sign_in_path_seam || Partitia::Support.sign_in_path)&.call(self)

      # The card's <title> (the engine's name), or nil
      def sign_in_page_title = nil

      def render_sign_in_required
        return head(:unauthorized) unless defined?(::Partitia::Ui::Views::SignInRequired)

        render ::Partitia::Ui::Views::SignInRequired.new(sign_in_path: principal_sign_in_path, page_title: sign_in_page_title),
               status: :unauthorized
      end
    end
  end
end
