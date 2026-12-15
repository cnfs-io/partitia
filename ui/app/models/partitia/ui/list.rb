module Partitia
  module Ui
    # A list screen's filters and sort, read from the query string and applied to a
    # relation. Subclass it per list and declare what may be filtered and sorted; nothing
    # else in the params reaches the query (no column name or direction is taken from them):
    #
    #   class LeadList < Partitia::Ui::List
    #     text :q, scope: :search                       # ?q=ann (a named scope, or columns:)
    #     select :status, choices: -> { [ [ "open", "Open" ], ... ] }   # ?status=open
    #     owner :owner                                  # ?owner=mine | none | <GlobalID>
    #     date_range :created, column: :created_at      # ?created_from=2026-01-01&created_to=…
    #     sort :name, :last_name, :first_name           # ?sort=name, ?sort=-name (descending)
    #     sort :created, :created_at
    #     default_sort "-created"
    #   end
    #
    #   list = LeadList.new(Lead.includes(:owner), params, user: current_user, owners: candidates)
    #   list.results  # the relation, filtered and ordered
    #
    # Partitia::Ui::ListFilters draws the filters as a GET form and Partitia::Ui::SortHeader
    # the column headers as links, so the whole state lives in the URL (no JavaScript,
    # ADR 0008). Each filter and sort takes `if:` (a callable): false hides it and ignores
    # its params (a column an app's mode does not have).
    class List
      SORT_PARAM = "sort".freeze

      class_attribute :filter_definitions, instance_writer: false, default: {}.freeze
      class_attribute :sort_definitions, instance_writer: false, default: {}.freeze
      class_attribute :default_sort_value, instance_writer: false, default: nil

      class << self
        # Contains (case-insensitive LIKE; ILIKE on Postgres): a named scope taking the
        # term (`scope:`), else any of `columns` (the model's, or Arel attributes)
        def text(name, columns: nil, scope: nil, **opts) = add_filter(TextFilter.new(name, columns: columns, scope: scope, **opts))

        # One of `choices` (a callable: [[value, label], ...]); `apply` (relation, value)
        # filters, else where(column => value); `otherwise` (relation) applies when none is
        # chosen (a default view: active leads, open deals)
        def select(name, choices:, column: name, apply: nil, otherwise: nil, **opts)
          add_filter(SelectFilter.new(name, choices: choices, column: column, apply: apply, otherwise: otherwise, **opts))
        end

        # Whose record: mine (the list's user), none, or one of the list's owners by GlobalID
        def owner(name, column: name, **opts) = add_filter(OwnerFilter.new(name, column: column, **opts))

        # A day range on a date or datetime column: <name>_from and <name>_to (ISO dates), either open
        def date_range(name, column:, **opts) = add_filter(DateRangeFilter.new(name, column: column, **opts))

        # A sortable column: by `columns` (the model's, or Arel attributes) or by `using`
        # (relation, :asc | :desc) for anything else (an association's column)
        def sort(key, *columns, using: nil, **opts)
          self.sort_definitions = sort_definitions.merge(key.to_s => Sort.new(key, columns: columns, using: using, **opts)).freeze
        end

        # "key" or "-key" (descending): the order when the params name none
        def default_sort(value)
          self.default_sort_value = value.to_s
        end

        private

        def add_filter(filter)
          self.filter_definitions = filter_definitions.merge(filter.name.to_s => filter).freeze
        end
      end

      attr_reader :user, :owners

      # params: the request's (ActionController::Parameters or a Hash); only declared keys are
      # read, and only String values. user: whom "mine" means. owners: whom the owner filter
      # offers (records with a GlobalID). owner_label: (owner) -> its name.
      def initialize(relation, params = {}, user: nil, owners: [], owner_label: Partitia::Ui.user_label)
        @relation = relation
        @params = params
        @user = user
        @owners = owners
        @owner_label = owner_label
      end

      # The filters and sorts in play (their `if:` holds)
      def filters = @filters ||= filter_definitions.values.select(&:enabled?)

      def sorts = @sorts ||= sort_definitions.values.select(&:enabled?)

      def filter(name) = filters.find { |f| f.name.to_s == name.to_s }

      # A filter's value, when its params hold a valid one (else nil): a String, or for a
      # date range a Range of Dates
      def value(name)
        @values ||= filters.to_h { |f| [ f.name.to_s, f.value(self) ] }
        @values[name.to_s]
      end

      def filtered? = filters.any? { |f| value(f.name) }

      # The relation, filtered and ordered
      def results
        relation = filters.reduce(@relation) { |rel, f| f.apply(rel, value(f.name), self) }
        sort = sort_definition
        return relation unless sort

        sort.apply(relation, sort_direction)
      end

      # The current sort's key (a String), the params' when declared, else the default
      def sort_key = sort_definition&.key&.to_s

      def sort_direction = (sort_param || default_sort_value).to_s.start_with?("-") ? :desc : :asc

      def sorted_by?(key) = sort_key == key.to_s

      # The list's state as query params (declared keys with a value), merged with `changes`
      # (nil removes a key): what a link that keeps the filters carries
      def query(**changes)
        state = filters.flat_map(&:param_names).to_h { |name| [ name, raw(name) ] }
        state[SORT_PARAM] = sort_param if sort_param
        state.merge(changes.transform_keys(&:to_s)).compact_blank
      end

      # The query for a column header: sorted by `key`, ascending first, the other way when it
      # already is
      def sort_query(key)
        value = sorted_by?(key) && sort_direction == :asc ? "-#{key}" : key.to_s
        value = nil if value == default_sort_value
        query(sort: value)
      end

      # The query with no filter, keeping the sort
      def clear_query = sort_param ? { SORT_PARAM => sort_param } : {}

      def owner_label(owner) = @owner_label.call(owner)

      # The params' String at `name`, stripped, else nil
      def raw(name)
        value = @params[name.to_s] || @params[name.to_sym]
        value.strip.presence if value.is_a?(String)
      end

      private

      def sort_param
        value = raw(SORT_PARAM)
        value if value && sorts.any? { |s| s.key.to_s == value.delete_prefix("-") }
      end

      def sort_definition
        key = (sort_param || default_sort_value).to_s.delete_prefix("-")
        sorts.find { |s| s.key.to_s == key }
      end
    end
  end
end
