module Partitia
  module Anfs
    # A space (wsm): what the sources define, and the state of the installed one. name is wsm's
    # space (org/path: "anfs", "cnfs/partitia"), id its install's id (nil until installed).
    #
    #   Space.all                        wsm.space.list
    #   Space.all(status: "ok")          its filters (globs): status, space, dir, ...
    #   Space.find("anfs")               wsm.space.show: its repos, skills, space.yml; NotFound
    #   space.items(state: "draft")      its docs store's (Item, Question, Document, Report)
    #   Space.create("acme/marketing")   wsm.space.create (write grant): the space.yml from defaults, committed
    class Space < Resource
      attribute :name, :string
      attribute :id, :string
      attribute :status, :string
      attribute :dir, :string
      attribute :file, :string
      attribute :coordinator, :string
      attribute :note, :string
      attribute :missing, :integer
      attribute :wrong, :integer
      attribute :in_the_way, :integer
      attribute :leftover, :integer
      # wsm.space.show's
      attribute :space_yml, :string
      attribute :merged, :string
      attribute :repos, default: -> { [] }
      attribute :skills, default: -> { [] }
      attribute :links, default: -> { [] }
      attribute :files, default: -> { [] }
      attribute :machines, default: -> { [] }
      attribute :containers, default: -> { [] }
      attribute :recorded, default: -> { [] }

      RENAMES = { space: :name }.freeze

      class << self
        def all(**filters)
          anfs(:list, "wsm.space.list") { |client| client.wsm.space.list(**filters) }.map { from(it, renames: RENAMES) }
        end

        def find(name)
          name = name.to_s
          result = or_not_found("no space #{name}", -> { all.none? { it.name == name } }) do
            anfs(:show, "wsm.space.show", space: name) { |client| client.wsm.space.show(space: name) }
          end
          from(result, renames: RENAMES)
        end

        def find_by(name:)
          find(name)
        rescue NotFound
          nil
        end

        # A new space from the defaults of every tool's section (wsm section list), answers by
        # section over them ({"stores" => {"store" => "own"}}); committed in its source
        def create(name, answers: nil, commit: true)
          write(:create, "wsm.space.create", space: name) do |client|
            client.wsm.space.create(space: name, answers: answers && JSON.generate(answers), commit:, yes: true)
          end
          report("anfs.space.created", space: name)
          find(name)
        end
      end

      def to_key = [ name ]
      def to_param = name

      def installed? = id.present? && status != "not installed"

      def items(**filters) = Item.where(space: name, **filters)
      def questions(**filters) = Question.where(space: name, **filters)
      def documents(**filters) = Document.where(space: name, **filters)
      def reports(**filters) = Report.where(space: name, **filters)

      def reload = self.class.find(name)
    end
  end
end
