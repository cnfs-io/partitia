module Partitia
  module Anfs
    # The client anfs-model's models call (::Anfs::Model.client is one): every call to the
    # engine's shared SDK client, a write refused before it leaves under the read grant, each
    # call a span (partitia_anfs.<noun>.<verb>, with its method: partitia_anfs.item.update), each
    # write that succeeded a Rails.event (anfs.<noun>.<past>: anfs.item.updated, with its method
    # and params, the sensitive ones masked). What is a write, Grants says. The errors are the
    # SDK's and anfs-model's as they are (the engine maps them to HTTP statuses): a model needs
    # them so, a refusal being its errors.
    class Gateway
      # A write's verb in the past tense, for its event (the verbs the models write with; any
      # other is its verb)
      PAST = { "create" => "created", "update" => "updated", "remove" => "removed", "ask" => "asked",
               "answer" => "answered", "install" => "installed", "move" => "moved", "promote" => "promoted",
               "verify" => "verified" }.freeze

      # A setting in a param's value, as the tools take them (assignment: ["state=done"])
      ASSIGNMENT = /\A([^=\s]+)=/

      def call(method, params = {}, &)
        method, params = method.method, method.params if method.is_a?(::Anfs::SDK::Request)
        through(method, params) { Partitia::Anfs.client.call(method, params, &) }
      end

      # The result as anfs gave it, never typed: what anfs-model's own gateway reads and writes by
      def call_raw(method, params = {})
        through(method, params) { Partitia::Anfs.client.call_raw(method, params) }
      end

      def request(...) = Partitia::Anfs.client.request(...)
      def url = Partitia::Anfs.client.url

      private

      # The block's call to the client: refused when it is a write the grant does not cover, a span,
      # and a write that succeeded an event
      def through(method, params, &)
        write = Partitia::Anfs.grants.write?(method, params)
        Partitia::Anfs.writable!(method) if write
        noun, verb = words(method)
        result = ActiveSupport::Notifications.instrument("partitia_anfs.#{noun}.#{verb}", method:, &)
        report(noun, verb, method, params) if write
        result
      end

      # A method's noun and verb: dsm.item.update is item, update; stm.list is stm, list
      def words(method)
        tool, *rest = method.split(".")
        rest.size >= 2 ? rest.last(2) : [ tool, rest.last ]
      end

      def report(noun, verb, method, params)
        return unless Rails.respond_to?(:event)

        Rails.event.notify("anfs.#{noun}.#{PAST.fetch(verb, verb)}", method:,
                           params: masked(params.to_h.transform_keys(&:to_s).except("yes"), Partitia::Anfs.grants.sensitive(method)))
      end

      # A copy without what the app keeps out of its logs (support's RedactionConfig: its
      # filter_parameters and the family's names): the params and nested values by their names, a
      # KEY=VALUE by its KEY, which no ParameterFilter sees; and without the params anfs marks
      # sensitive (marked: their names)
      def masked(params, marked)
        mask_assignments(Partitia::Support::RedactionConfig.filter(params))
          .to_h { |name, value| [ name, marked.include?(name) ? Partitia::Support::RedactionConfig::MASK : value ] }
      end

      def mask_assignments(value)
        case value
        when Hash then value.transform_values { mask_assignments(it) }
        when Array then value.map { mask_assignments(it) }
        when ASSIGNMENT
          key = Regexp.last_match(1)
          Partitia::Support::RedactionConfig.sensitive_field?(key) ? "#{key}=#{Partitia::Support::RedactionConfig::MASK}" : value
        else value
        end
      end
    end
  end
end
