module Partitia
  module Anfs
    # An item of a space's docs store (dsm): a plan, task, bug or idea, its state draft, ready,
    # done or dropped. space is the wsm space whose store it is.
    #
    #   Item.where(space: "anfs", state: "draft", kind: "plan")   wim.item.list (its filters: globs)
    #   Item.where(space: "anfs", state: "ready", limit: 50, offset: 100)
    #                                                             a page of it, dsm's (its LIMIT and
    #                                                             OFFSET): a Page of items, its total
    #   Item.find("anfs-g61vs", space: "anfs")                    wim.item.show: body, sections; NotFound
    #   Item.create(space: "anfs", title: "...", kind: "task")    wim.item.create (write grant)
    #   item.update_state("done", note: "...")                    wim.item.update (write grant), committed
    #   item.questions / item.ask("Ship it?", type: "bool")       dsm.record.question.list / dsm.record.ask
    class Item < Resource
      attribute :space, :string
      attribute :id, :string
      # the word it is said by while active (dsm gives it one); aliases: every name it is found by
      attribute :alias, :string
      attribute :title, :string
      attribute :kind, :string
      attribute :state, :string
      attribute :unit, :string
      attribute :priority, :integer
      attribute :assignee, :string
      attribute :needs, :string
      attribute :needs_line, :string
      attribute :progress, :string
      attribute :created, :date
      attribute :closed, :date
      attribute :blocked, :boolean
      attribute :depth, :integer
      attribute :unblocks, :integer
      attribute :tasks_done, :integer
      attribute :tasks_total, :integer
      attribute :store, :string
      attribute :path, :string
      attribute :url, :string
      attribute :tags, default: -> { [] }
      attribute :after, default: -> { [] }
      attribute :aliases, default: -> { [] }
      attribute :blocks, default: -> { [] }
      attribute :blocked_by, default: -> { [] }
      attribute :repos, default: -> { [] }
      attribute :branches, default: -> { [] }
      attribute :commits, default: -> { [] }
      # wim.item.show's
      attribute :body, :string
      attribute :updated, :date
      attribute :sections, default: -> { {} }
      attribute :fields, default: -> { {} }
      attribute :documents, default: -> { [] }
      attribute :backlinks, default: -> { [] }
      attribute :refs, default: -> { [] }
      attribute :commit_log, default: -> { [] }

      KINDS = %w[plan bug idea task].freeze
      STATES = %w[draft ready done dropped].freeze

      class << self
        # The items dsm lists, an Array; given limit, offset or after (a page's next_cursor), a Page
        # of them as dsm paged it (core's table.sh: the filters, then the page; nothing sliced here)
        def where(space: nil, limit: nil, offset: nil, after: nil, **filters)
          space = Partitia::Anfs.space!(space)
          result = anfs(:list, "wim.item.list", space:, limit:, offset:) do |client|
            client.wim.item.list(space:, limit:, offset:, after:, **filters)
          end
          return result.map { from(it, space:) } unless result.is_a?(SDK::Page)

          SDK::Page.new(rows: result.rows.map { from(it, space:) }.freeze, total: result.total, offset: result.offset,
                        next_cursor: result.next_cursor)
        end

        def all(space: nil) = where(space:)

        def find(id, space: nil)
          space = Partitia::Anfs.space!(space)
          id = id.to_s
          result = or_not_found("no item #{id} in #{space}", -> { where(space:, id:).none? { it.id == id } }) do
            anfs(:show, "wim.item.show", space:, ref: id) { |client| client.wim.item.show(space:, ref: id) }
          end
          # show reads a unit or a document by the same ref: an item is what this finds
          raise NotFound, "#{id} in #{space} is a #{result.type}, not an item" if result.type.present? && result.type != "item"

          from(result, space:)
        end

        def find_by(id:, space: nil)
          find(id, space:)
        rescue NotFound
          nil
        end

        # A new item (its fresh id from dsm); written in the store, not committed (wim create
        # commits nothing: anfs-qprbt)
        def create(title:, space: nil, kind: nil, unit: nil, state: nil, after: nil, needs: nil)
          space = Partitia::Anfs.space!(space)
          result = write(:create, "wim.item.create", space:) do |client|
            client.wim.item.create(space:, title:, kind:, unit:, state:, after: after && Array(after).join(","), needs:)
          end
          id = created_id(result) || raise(Error, "wim create said no id: #{result.inspect}")
          report("anfs.item.created", space:, id:)
          find(id, space:)
        end

        private

        # The id an action's messages carry ({"id": ...}), or the path's
        def created_id(result)
          message = Array(result).find { it.is_a?(Hash) && (it["id"] || it["path"]) }
          return message["id"] if message&.dig("id")

          path = message&.dig("path") || (result.is_a?(String) ? result[%r{items/\S+\.md}] : nil)
          path && File.basename(path.to_s)[/\A[a-z0-9]+-[a-z0-9]+/]
        end
      end

      def to_key = [ space, id ]
      def to_param = id

      STATES.each { |name| define_method(:"#{name}?") { state == name } }

      # Sets its state (draft, ready, done, dropped), with a line in its log; committed by dsm
      def update_state(new_state, note: nil)
        self.class.send(:write, :update_state, "wim.item.update", space:, id:) do |client|
          client.wim.item.update(space:, id:, assignment: [ "state=#{new_state}" ], note:)
        end
        self.class.send(:report, "anfs.item.state_changed", space:, id:, from: state, to: new_state.to_s)
        self.state = new_state.to_s
        self
      end

      def questions(**filters) = Question.where(space:, item: id, **filters)

      def ask(prompt, type: nil, options: nil, by: nil)
        Question.ask(space:, item: id, prompt:, type:, options:, by:)
      end

      def reload = self.class.find(id, space:)
    end
  end
end
