# frozen_string_literal: true

require "test_helper"
require "active_job"
require "action_controller"
require "rack/mock"
require "active_support/testing/event_reporter_assertions"

class Partitia::Support::EventContextTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::EventReporterAssertions

  EventContext = Partitia::Support::EventContext
  ActiveJob::Base.logger = Logger.new(nil)

  class ContextJob < ActiveJob::Base
    include Partitia::Support::EventContext::Job

    def perform = ActiveSupport.event_reporter.notify("test.job.ran")
  end

  # Metal, not Base: Base loads rails-html-sanitizer, which defines Rails (this suite runs without)
  class ContextController < ActionController::Metal
    include AbstractController::Callbacks
    include Partitia::Support::EventContext::Controller

    def index
      ActiveSupport.event_reporter.notify("test.request.served")
      self.response_body = "ok"
    end
  end

  setup { ActiveSupport.event_reporter.clear_context }

  teardown do
    EventContext.reset!
    ActiveSupport.event_reporter.clear_context
  end

  test "capture puts the providers' values and the extras in Rails.event's context" do
    EventContext.provide(:tenant) { "acme" }
    EventContext.provide(:nothing) { nil }
    EventContext.provide(:broken) { raise "no" }

    EventContext.capture(request_id: "r1")

    assert_equal({ tenant: "acme", request_id: "r1" }, ActiveSupport.event_reporter.context)
    event = assert_event_reported("crm.deal.won") { ActiveSupport.event_reporter.notify("crm.deal.won", id: 1) }
    assert_equal({ tenant: "acme", request_id: "r1" }, event[:context])
  end

  test "set leaves nil values out and adds to what is there" do
    EventContext.set(request_id: "r1")
    EventContext.set(principal: "urn:p", tenant: nil)

    assert_equal({ request_id: "r1", principal: "urn:p" }, EventContext.current)
  end

  test "provide needs a block" do
    assert_raises(ArgumentError) { EventContext.provide(:tenant) }
  end

  test "names follow <engine>.<record>.<verb>" do
    assert EventContext.valid_name?("crm.deal.won")
    assert EventContext.valid_name?("chatter.message.created")
    refute EventContext.valid_name?("appwork_crm.deal")
    refute EventContext.valid_name?("Crm.Deal.won")
    refute EventContext.valid_name?("crm.deal.won.again")
  end

  test "a job's events carry its id, class and the providers', and the caller's context comes back" do
    EventContext.provide(:tenant) { "acme" }
    EventContext.set(request_id: "r1")
    job = ContextJob.new

    event = assert_event_reported("test.job.ran") { job.perform_now }

    assert_equal({ request_id: "r1", tenant: "acme", job_id: job.job_id, job: ContextJob.name }, event[:context])
    assert_equal({ request_id: "r1" }, EventContext.current)
  end

  test "a request's events carry its request id and the providers', before the app's own callbacks" do
    EventContext.provide(:tenant) { "acme" }
    env = Rack::MockRequest.env_for("/", "action_dispatch.request_id" => "req-1")

    event = assert_event_reported("test.request.served") { ContextController.action(:index).call(env) }

    assert_equal({ tenant: "acme", request_id: "req-1" }, event[:context])
  end
end
