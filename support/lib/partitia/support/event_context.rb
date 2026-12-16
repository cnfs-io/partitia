require "active_support"
require "active_support/concern"

module Partitia
  module Support
    # Rails.event's context, set once per request and per job (support D6, D8), so every event
    # an engine reports carries who and where without the engine saying so:
    #
    #   request_id  the request's id (ActionDispatch::RequestId), in a request
    #   job_id, job the job's id and class, in a job
    #   tenant      from the provider partitia-tenanted registers
    #   principal   the signed-in principal's URN, set by partitia-iam once it resolves one
    #
    # Engines only report: `Rails.event.notify("crm.deal.won", id: deal.id)`. Names are
    # `<engine>.<record>.<verb>` (NAME): the engine's short name, never `appwork_crm.` or
    # `partitia_iam.`. Renaming an event is a breaking change. ActiveSupport::Notifications
    # (Instrumentable) stays for what has a duration: spans.
    #
    # Rails clears the context when the executor completes (each request, each job); a job
    # performed inline keeps its caller's context once it is done (around_perform restores it).
    #
    # An engine that knows a piece of context registers a provider, read when a request or a
    # job starts:
    #
    #   Partitia::Support::EventContext.provide(:tenant) { MyTenancy.current }
    module EventContext
      # <engine>.<record>.<verb>: lower snake case, three segments
      NAME = /\A[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*\z/

      class << self
        # key => callable, in registration order
        def providers = (@providers ||= {})

        def provide(key, &provider)
          raise ArgumentError, "provide(#{key.inspect}) needs a block" unless provider

          providers[key.to_sym] = provider
        end

        # What the providers say now; a provider that raises or returns nil adds nothing
        def provided
          providers.each_with_object({}) do |(key, provider), out|
            value = provider.call
            out[key] = value unless value.nil?
          rescue StandardError
            next
          end
        end

        # Add to the current context (nil values are left out)
        def set(**values)
          values = values.compact
          reporter.set_context(values) unless values.empty?
        end

        # The providers' values and `extra`, into the current context
        def capture(**extra) = set(**provided, **extra)

        def current = reporter.context

        # Whether `name` follows the convention
        def valid_name?(name) = NAME.match?(name.to_s)

        # Forget the providers (specs)
        def reset! = (@providers = nil)

        def reporter = ActiveSupport.event_reporter
      end

      # Every controller (on_load(:action_controller)): the first before_action, so what the
      # app's own callbacks report carries it
      module Controller
        extend ActiveSupport::Concern

        included do
          before_action :partitia_event_context
        end

        private

        def partitia_event_context
          EventContext.capture(request_id: request.request_id)
        end
      end

      # Every job (on_load(:active_job)), inside activerecord-tenanted's tenant
      module Job
        extend ActiveSupport::Concern

        included do
          around_perform do |job, block|
            before = EventContext.current
            EventContext.capture(job_id: job.job_id, job: job.class.name)
            block.call
          ensure
            EventContext.reporter.clear_context
            EventContext.set(**before)
          end
        end
      end

      ActiveSupport.on_load(:action_controller) { include Partitia::Support::EventContext::Controller }
      ActiveSupport.on_load(:active_job) { include Partitia::Support::EventContext::Job }
    end
  end
end
