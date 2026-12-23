module Partitia
  module Anfs
    # What every model of the toolkit API is: ActiveModel attributes built from the SDK's typed
    # results (a frozen Data, or a Hash where the schema declares none), each verb a span
    # (partitia_anfs.<model>.<verb>) and its errors the engine's. Nothing is stored here: a
    # model is what anfs said when it was read; reload reads it again.
    class Resource
      include ActiveModel::API
      include ActiveModel::Attributes
      include ActiveModel::Serializers::JSON
      include Partitia::Support::Logging
      include Partitia::Support::Instrumentable

      class << self
        # One built from an SDK result: the attributes it knows (renames: the result's key =>
        # the attribute), the others left out, so a new field in a result is compatible
        def from(result, renames: {}, **extra)
          values = plain(result).transform_keys(&:to_s)
          renames.each { |key, name| values[name.to_s] = values.delete(key.to_s) if values.key?(key.to_s) }
          new(**values.slice(*attribute_names).symbolize_keys.merge(extra))
        end

        # A result as a Hash, string or symbol keys, nested results as Hashes
        def plain(result)
          case result
          when Hash then result
          when nil then {}
          else result.respond_to?(:to_h) ? result.to_h : {}
          end
        end

        private

        # The block's result, given the shared client: instrumented as partitia_anfs.<model>.<verb>
        # with the method's name, the SDK's errors raised as the engine's
        def anfs(verb, method, **payload)
          instrument(verb, method:, **payload) do
            Errors.translate { yield Partitia::Anfs.client }
          end
        end

        # The block's result. anfs's show fails with exit 1 when there is no such thing, as it does
        # for any failure: then missing (a listing call) says which, and NotFound is raised when
        # it is missing
        def or_not_found(what, missing)
          yield
        rescue CallFailed => e
          raise if e.is_a?(NeedsTerminal) || e.exit_code != 1 || !missing.call

          raise NotFound, "#{what}: #{e.message}"
        end

        # A write's verb: refused before any request unless the grant is write
        def write(verb, method, **payload, &)
          Partitia::Anfs.writable!(method)
          anfs(verb, method, **payload, &)
        end

        # Rails.event, for what a write did (<engine>.<record>.<verb>, support D8)
        def report(name, **payload)
          Rails.event.notify(name, **payload) if Rails.respond_to?(:event)
        end
      end

      # Every model was read from anfs
      def persisted? = true

      def ==(other) = other.instance_of?(self.class) && other.to_key == to_key
      alias eql? ==

      def hash = [ self.class, to_key ].hash

      def inspect = "#<#{self.class.name} #{to_key&.join('/')}>"
    end
  end
end
