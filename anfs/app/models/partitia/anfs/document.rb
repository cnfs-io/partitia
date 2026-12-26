module Partitia
  module Anfs
    # A document of a space's docs store (dsm): an adr, standard, guide, note, research,
    # review, report, ... path is its path in the store (adr/0001-x.md).
    #
    #   Document.where(space: "anfs", type: "adr")    dsm.doc.list (its filters: globs)
    #   Document.find("adr/0001-x.md", space: "anfs") dsm.record.show: its body; NotFound
    class Document < Resource
      attribute :space, :string
      attribute :path, :string
      attribute :type, :string
      attribute :title, :string
      attribute :description, :string
      attribute :status, :string
      attribute :unit, :string
      attribute :date, :date
      attribute :updated, :date
      attribute :url, :string
      attribute :file, :string
      attribute :attached_to, :string
      attribute :attached_kind, :string
      attribute :frozen, :boolean
      attribute :typed, :boolean
      attribute :generated, :string
      attribute :verified, :string
      attribute :tags, default: -> { [] }
      attribute :items, default: -> { [] }
      attribute :decisions, default: -> { [] }
      attribute :justifies, default: -> { [] }
      attribute :supersedes, default: -> { [] }
      attribute :superseded_by, default: -> { [] }
      attribute :linked_from, default: -> { [] }
      # dsm.record.show's
      attribute :body, :string
      attribute :sections, default: -> { {} }

      class << self
        def where(space: nil, **filters)
          space = Partitia::Anfs.space!(space)
          filters = default_filters.merge(filters)
          anfs(:list, "dsm.doc.list", space:) { |client| client.dsm.doc.list(space:, **filters) }.map { from(it, space:) }
        end

        def all(space: nil) = where(space:)

        def find(path, space: nil)
          space = Partitia::Anfs.space!(space)
          path = path.to_s
          result = or_not_found("no document #{path} in #{space}", -> { where(space:, path:).none? { it.path == path } }) do
            anfs(:show, "dsm.record.show", space:, ref: path) { |client| client.dsm.record.show(space:, ref: path) }
          end
          raise NotFound, "#{path} in #{space} is not a document" if result.type.blank? || result.type == "item"
          raise NotFound, "#{path} in #{space} is a #{result.type}" unless type_matches?(result.type)

          # show's path is the file's (absolute), the list's the store's: path stays the store's
          from(result, space:).tap { it.path = path }
        end

        def find_by(path:, space: nil)
          find(path, space:)
        rescue NotFound
          nil
        end

        private

        # What where asks when not told (Report: its type)
        def default_filters = {}

        def type_matches?(_type) = true
      end

      def to_key = [ space, path ]
      def to_param = path

      def reload = self.class.find(path, space:)
    end
  end
end
