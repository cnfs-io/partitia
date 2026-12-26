module Partitia
  module Anfs
    # A question asked of the person about an item (dsm: items/<id>.qa.yml), answered beside it
    # in the anfs ui or here. id is the question's within its item (Q1, Q2, ...).
    #
    #   Question.where(space: "anfs", state: "open")                 dsm.record.question.list
    #   Question.where(space: "anfs", item: "anfs-g61vs")
    #   Question.ask(space:, item:, prompt: "Ship it?", type: "bool")  dsm.record.ask (write grant)
    #   question.answer(true, note: "...")                           dsm.record.answer (write grant)
    class Question < Resource
      attribute :space, :string
      attribute :item, :string
      attribute :id, :string
      attribute :title, :string
      attribute :item_state, :string
      attribute :unit, :string
      attribute :url, :string
      attribute :file, :string
      attribute :round, :integer
      attribute :prompt, :string
      attribute :type, :string
      attribute :options, default: -> { [] }
      attribute :state, :string
      attribute :value
      attribute :note, :string
      attribute :asked_by, :string
      attribute :session, :string
      attribute :asked_at, :datetime
      attribute :answered_by, :string
      attribute :answered_at, :datetime

      TYPES = %w[bool select multi text].freeze
      STATES = %w[open answered discuss withdrawn].freeze

      class << self
        # state: one, or several (open, answered, discuss, withdrawn)
        def where(space: nil, item: nil, state: nil)
          space = Partitia::Anfs.space!(space)
          state = Array(state).join(",").presence
          rows = anfs(:list, "dsm.record.question.list", space:) { |client| client.dsm.record.question.list(space:, id: item, state:) }
          Array(rows).map { from(it, space:) }
        end

        def find(item, id, space: nil)
          where(space:, item:).find { it.id == id.to_s } ||
            raise(NotFound, "no question #{id} of #{item} in #{Partitia::Anfs.space!(space)}")
        end

        # Asks one question of the person (type text unless given; options for select and
        # multi), committed by dsm; the question asked
        def ask(item:, prompt:, space: nil, type: nil, options: nil, by: nil)
          space = Partitia::Anfs.space!(space)
          result = write(:ask, "dsm.record.ask", space:, item:) do |client|
            client.dsm.record.ask(space:, id: item, question: prompt, type:, options: options && Array(options).join(","), by:)
          end
          ids = asked_ids(result)
          report("anfs.question.asked", space:, item:, questions: ids)
          asked = where(space:, item:)
          asked.select { ids.include?(it.id) }.last || asked.max_by { [ it.round.to_i, it.id.to_s.delete("^0-9").to_i ] }
        end

        private

        # The ids dsm ask's result names (its questions: ids, or rows with an id)
        def asked_ids(result)
          Array(result).flat_map { it.is_a?(Hash) ? Array(it["questions"]) : [] }
                       .map { it.is_a?(Hash) ? it["id"] : it }.compact.map(&:to_s)
        end
      end

      def to_key = [ space, item, id ]
      def to_param = id

      STATES.each { |name| define_method(:"#{name}?") { state == name } }

      # Answers it: bool true or false, select one of its options, multi a list of them (none:
      # []), text any; with a note. Committed by dsm
      def answer(value, note: nil, by: nil)
        wire = self.class.wire_value(value)
        self.class.send(:write, :answer, "dsm.record.answer", space:, item:) do |client|
          client.dsm.record.answer(space:, id: item, question: id, value: wire, note:, by:)
        end
        self.class.send(:report, "anfs.question.answered", space:, item:, question: id)
        self.value = value
        self.state = "answered"
        self
      end

      # A value as dsm answer takes it
      def self.wire_value(value)
        case value
        when true, false then value.to_s
        when Array then value.empty? ? "-" : value.join(",")
        else value.to_s
        end
      end
    end
  end
end
