module Partitia
  module Anfs
    # The client anfs-model's models call (::Anfs::Model.client is one): every call to the
    # engine's shared SDK client, a write refused before it leaves under the read grant, each
    # call a span (partitia_anfs.<noun>.<verb>, with its method: partitia_anfs.item.update), each
    # write that succeeded a Rails.event (anfs.<noun>.<past>: anfs.item.updated, with its method
    # and params). The errors are the SDK's and anfs-model's as they are (the engine maps them to
    # HTTP statuses): a model needs them so, a refusal being its errors.
    class Gateway
      # A write's verb in the past tense, for its event (the verbs the models write with; any
      # other is its verb)
      PAST = { "create" => "created", "update" => "updated", "remove" => "removed", "ask" => "asked",
               "answer" => "answered", "install" => "installed", "move" => "moved", "promote" => "promoted",
               "verify" => "verified" }.freeze

      def call(method, params = {}, &)
        method, params = method.method, method.params if method.is_a?(::Anfs::SDK::Request)
        write = SDK::GRANTS.fetch(method, "write") != "read"
        Partitia::Anfs.writable!(method) if write
        noun, verb = words(method)
        result = ActiveSupport::Notifications.instrument("partitia_anfs.#{noun}.#{verb}", method:) do
          Partitia::Anfs.client.call(method, params, &)
        end
        report(noun, verb, method, params) if write
        result
      end

      def request(...) = Partitia::Anfs.client.request(...)
      def url = Partitia::Anfs.client.url

      private

      # A method's noun and verb: wim.item.update is item, update; stm.list is stm, list
      def words(method)
        tool, *rest = method.split(".")
        rest.size >= 2 ? rest.last(2) : [ tool, rest.last ]
      end

      def report(noun, verb, method, params)
        return unless Rails.respond_to?(:event)

        Rails.event.notify("anfs.#{noun}.#{PAST.fetch(verb, verb)}", method:,
                           params: params.to_h.transform_keys(&:to_s).except("yes"))
      end
    end
  end
end
