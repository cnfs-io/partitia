require "active_support/lazy_load_hooks"
require "active_support/core_ext/string/inflections"
require_relative "event_context"

module Partitia
  module Support
    # How a host app extends an engine's models (support D9): add-only modules, registered by
    # name, included through the model's load hook.
    #
    # The engine model ends with the class macro (on every ActiveRecord::Base):
    #
    #   class Contact < ApplicationRecord
    #     has_many :deals
    #     extension_point   # the last statement: runs the :appwork_crm_contact load hook
    #   end
    #
    # The host lists its extensions in one initializer, by name (engine models can't be
    # referenced from an initializer; nothing autoloads yet):
    #
    #   Partitia::Support.extend_model "Appwork::Crm::Contact", with: "Lgat::Crm::ContactExtension"
    #   Partitia::Support.on_event "crm.deal.won", job: "Lgat::Crm::EnrollFromDealJob"
    #
    # The module is included when the model loads, and again on every reload (the model's last
    # line runs the hook again; the module's name is resolved afresh). It may only add: a module
    # whose methods, scopes or associations would replace the model's raises Conflict, at the
    # include, in every environment. Every registration is resolved after boot and after each
    # reload (verify!): an unknown model, module or job, or a model without an extension_point,
    # raises then rather than never applying.
    module Extensions
      Error = Class.new(StandardError)
      # A module that would replace an existing method, scope or association of the model
      Conflict = Class.new(Error)

      # Class macro for engine models (extended onto ActiveRecord::Base below)
      module Extensible
        # The last statement of the model's class body: runs its load hook, so host extensions
        # are included now and after every reload (Rails' own pattern: ActiveStorage::Blob).
        def extension_point
          @partitia_extension_point = Extensions.point_name(name)
          ActiveSupport.run_load_hooks(@partitia_extension_point, self)
        end

        # Whether this class (not a parent) declared an extension_point
        def extension_point? = instance_variable_defined?(:@partitia_extension_point)
      end

      class << self
        # The load hook a model's extension_point runs: "Appwork::Crm::Contact" =>
        # :appwork_crm_contact (its full name, underscored)
        def point_name(class_name) = class_name.to_s.underscore.tr("/", "_").to_sym

        # [[model name, module name], ...] in registration order
        def registrations = (@registrations ||= [])

        # Register `with` (a module's name) for the model named `target`. Strings only.
        def extend_model(target, with:)
          target = name_of(target, :model)
          mod = name_of(with, :with)
          raise Error, "extend_model after boot (#{target}, #{mod}): register in an initializer" if registrations.frozen?
          return if registrations.include?([ target, mod ])

          registrations << [ target, mod ]
          ActiveSupport.on_load(point_name(target)) { Extensions.apply(self, mod) }
        end

        # Include the module named `module_name` into `klass`, refusing one that would replace
        # what the model already has
        def apply(klass, module_name)
          mod = resolve(module_name, "module")
          return if klass.include?(mod)

          clobbered = shadowed(klass, mod)
          before = snapshot(klass)
          klass.include(mod)
          clobbered |= replaced(klass, before)
          return if clobbered.empty?

          raise Conflict, "#{module_name} would replace #{klass.name}'s #{clobbered.join(', ')}: " \
                          "an extension may only add (ask the engine for a slot to change what it does)"
        end

        # Resolve every registration: the module, the model (which loads it, and so applies the
        # module through its hook), that the model is an extension_point and has the module;
        # then every on_event job. Run after boot and after every reload.
        def verify!
          registrations.each do |target, module_name|
            mod = resolve(module_name, "module")
            klass = resolve(target, "model")
            unless klass.respond_to?(:extension_point?) && klass.extension_point?
              raise Error, "#{target} is not an extension point (extend_model #{target.inspect}, with: #{module_name.inspect}): " \
                           "the engine's model must end with extension_point"
            end
            raise Error, "#{module_name} was not applied to #{target}" unless klass.include?(mod)
          end
          EventJobs.verify!
          true
        end

        # No registration after boot (the railtie freezes once the app has initialized)
        def freeze! = registrations.freeze

        # Forget every registration (specs; load hooks already registered stay)
        def reset!
          @registrations = nil
          EventJobs.reset!
        end

        def resolve(name, what)
          name.safe_constantize || raise(Error, "unknown #{what} #{name}")
        end

        private

        def name_of(value, what)
          raise ArgumentError, "#{what}: give a name (a String), not #{value.inspect}" unless value.is_a?(String) || value.is_a?(Symbol)

          value.to_s.delete_prefix("::")
        end

        # Methods the module defines that the model already has: the model's own would win,
        # or the module's would replace a concern's
        def shadowed(klass, mod)
          names = own_methods(mod).select { |m| defined_on?(klass, m) }.map { |m| "##{m}" }
          class_methods = mod.const_defined?(:ClassMethods, false) ? mod.const_get(:ClassMethods, false) : nil
          names + (class_methods ? own_methods(class_methods).select { |m| defined_on?(klass.singleton_class, m) }.map { |m| ".#{m}" } : [])
        end

        # What the include replaced: an instance or class method (an association's accessors, a
        # scope) whose definition changed, or an association reflection. Names starting with "_"
        # are Rails' own bookkeeping (callback chains, class_attribute storage), which every
        # callback or validation rewrites.
        def replaced(klass, before)
          after = snapshot(klass)
          methods = before[:instance].filter_map { |m, meth| "##{m}" if after[:instance][m] != meth }
          methods += before[:class].filter_map { |m, meth| ".#{m}" if after[:class][m] != meth }
          reflections = before[:reflections].filter_map { |k, r| "association #{k}" unless after[:reflections][k].equal?(r) }
          methods + reflections
        end

        def snapshot(klass)
          { instance: methods_of(klass), class: methods_of(klass.singleton_class),
            reflections: (klass.respond_to?(:_reflections) ? klass._reflections.dup : {}) }
        end

        def methods_of(mod)
          (mod.instance_methods + mod.private_instance_methods + mod.protected_instance_methods)
            .reject { |m| m.start_with?("_") }.uniq.to_h { |m| [ m, mod.instance_method(m) ] }
        end

        def own_methods(mod)
          mod.instance_methods(false) + mod.private_instance_methods(false) + mod.protected_instance_methods(false)
        end

        def defined_on?(mod, name)
          mod.method_defined?(name) || mod.private_method_defined?(name)
        end
      end

      ActiveSupport.on_load(:active_record) { extend Extensible }
    end

    # Rails.event -> a job, by name (support D9). The job is enqueued while the event is
    # reported, in the reporter's execution context, so a job that carries the tenant
    # (activerecord-tenanted's Job, captured when the job is built) carries the reporter's.
    # The job gets the payload's keys, and the event's context as `event_context:`:
    #
    #   def perform(deal_id:, **) = ...
    #
    # The payload arrives filtered: Rails.event applies filter_parameters before any
    # subscriber, so email:, token: and the like are "[FILTERED]". Pass ids; the job loads
    # the record.
    #
    # Delivery is at most once, in process; durability starts at the job. A subscriber's error
    # is raised in development and test and reported (not raised) in production, as Rails.event
    # does; hence a job, never work in the subscriber.
    module EventJobs
      class << self
        # event name => [job name, ...]
        def map = (@map ||= {})

        def on_event(name, job:)
          raise Extensions::Error, "on_event after boot (#{name}, #{job}): register in an initializer" if map.frozen?
          raise ArgumentError, "job: give a name (a String), not #{job.inspect}" unless job.is_a?(String)
          unless EventContext.valid_name?(name)
            raise ArgumentError, "on_event #{name.inspect}: events are named <engine>.<record>.<verb> (crm.deal.won)"
          end

          jobs = (map[name.to_s] ||= [])
          jobs << job.delete_prefix("::") unless jobs.include?(job.delete_prefix("::"))
          subscribe!
        end

        # The reporter's subscriber
        def emit(event)
          payload = event[:payload]
          payload = payload.respond_to?(:to_h) ? payload.to_h : { payload: payload }
          map.fetch(event[:name], []).each do |job|
            Extensions.resolve(job, "job").perform_later(**payload.symbolize_keys, event_context: event[:context].to_h)
          end
        end

        def verify! = map.each_value { |jobs| jobs.each { |job| Extensions.resolve(job, "job") } }

        def freeze! = map.freeze

        # Forget every mapping (specs). The subscription stays: it is once per process, and
        # filters on the map.
        def reset! = (@map = nil)

        private

        def subscribe!
          return if @subscribed

          reporter.subscribe(self) { |event| map.key?(event[:name]) }
          @subscribed = true
        end

        def reporter
          require "active_support"
          ActiveSupport.event_reporter
        end
      end
    end

    def self.extend_model(target, with:) = Extensions.extend_model(target, with: with)

    def self.on_event(name, job:) = EventJobs.on_event(name, job: job)
  end
end
