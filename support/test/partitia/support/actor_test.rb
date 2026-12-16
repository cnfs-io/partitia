# frozen_string_literal: true

require "test_helper"

class Partitia::Support::ActorTest < ActiveSupport::TestCase
  Controller = Struct.new(:current_user)
  View = Struct.new(:controller)
  Actor = Struct.new(:name, :email)

  # A controller with what ActsForPrincipal uses (render, head, helper_method)
  class EngineController
    def self.helper_method(*names) = (@helpers ||= []).concat(names)
    def self.helpers = @helpers

    include Partitia::Support::ActsForPrincipal

    attr_reader :rendered, :status

    def initialize(user) = @user = user

    def render(view, status:) = (@rendered, @status = view, status)
    def head(status) = @status = status

    def run = require_principal || :passed

    private

    def current_user = @user
  end

  teardown do
    Partitia::Support.reset_actor!
    Partitia::Support::Current.reset
    EngineController.actor_seam = EngineController.sign_in_path_seam = nil
  end

  test "the actor is the controller's current_user, by default" do
    assert_equal :ada, Partitia::Support.actor_for(Controller.new(:ada))
    assert_equal :ada, Partitia::Support.actor_for(View.new(Controller.new(:ada)))
    assert_nil Partitia::Support.actor_for(Object.new)
  end

  test "the app's current_actor replaces it, once for every engine" do
    Partitia::Support.current_actor = ->(_controller) { :bob }

    assert_equal :bob, Partitia::Support.actor_for(Controller.new(:ada))
    assert_equal :bob, Partitia::Support.actor_for(EngineController.new(:ada))
  end

  test "a seam must be callable" do
    %i[current_actor sign_in_path actor_label].each do |seam|
      assert_raises(ArgumentError, match: /must respond to #call/) { Partitia::Support.public_send(:"#{seam}=", "x") }
    end
  end

  test "labels an actor by name, else email, else to_s; actor_label replaces it" do
    assert_equal "Ada", Partitia::Support.label_for(Actor.new("Ada", "ada@example.test"))
    assert_equal "ada@example.test", Partitia::Support.label_for(Actor.new("", "ada@example.test"))
    assert_equal "ada", Partitia::Support.label_for(:ada)
    assert_nil Partitia::Support.label_for(nil)

    Partitia::Support.actor_label = ->(actor) { actor.email.upcase }

    assert_equal "ADA@EXAMPLE.TEST", Partitia::Support.label_for(Actor.new("Ada", "ada@example.test"))
  end

  test "parent_controller is the app's ApplicationController unless set" do
    assert_equal "::ApplicationController", Partitia::Support.parent_controller

    Partitia::Support.parent_controller = "::AdminController"

    assert_equal "::AdminController", Partitia::Support.parent_controller
  end

  test "ActsForPrincipal memoizes the actor, sets Current.actor and is a helper" do
    calls = 0
    Partitia::Support.current_actor = ->(controller) { calls += 1; controller.send(:current_user) }
    controller = EngineController.new(:ada)

    assert_equal :passed, controller.run
    assert_equal :ada, controller.send(:current_actor)
    assert_equal 1, calls
    assert_equal :ada, Partitia::Support::Current.actor
    assert_includes EngineController.helpers, :current_actor
  end

  test "require_principal: 401 without an actor, and without partitia-ui a bare one" do
    controller = EngineController.new(nil)
    controller.run

    assert_equal :unauthorized, controller.status
    assert_nil controller.rendered
  end

  test "require_principal renders partitia-ui's SignInRequired with the app's sign-in path" do
    view = Struct.new(:sign_in_path, :page_title, keyword_init: true)
    stub_const("Partitia::Ui::Views::SignInRequired", view)
    Partitia::Support.sign_in_path = ->(_controller) { "/auth/login" }
    controller = EngineController.new(nil)
    controller.run

    assert_equal :unauthorized, controller.status
    assert_equal view.new(sign_in_path: "/auth/login", page_title: nil), controller.rendered
  end

  test "an engine's controller overrides the app's seams" do
    Partitia::Support.current_actor = ->(_controller) { :app }
    EngineController.actor_seam = ->(_controller) { :engine }

    assert_equal :engine, Partitia::Support.actor_for(EngineController.new(:ada))
  end
end
