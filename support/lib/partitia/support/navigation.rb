module Partitia
  module Support
    # The navigation contract (ADR 0008 §4): a registry of menu items, data only.
    # Engines add items from their engine initializer; a shell (partitia-ui's, or the
    # app's own layout) reads them. Nothing here renders.
    #
    #   Partitia::Support.navigation.add(
    #     :main, :tenants,                       # section, item id (unique per section)
    #     context: :platform,                    # or an array: %i[tenant platform]
    #     label: "partitia_ui.navigation.tenants",  # an i18n key; the shell translates it
    #     path: ->(view) { view.partitia_ui.tenants_path },
    #     icon: "building",                      # a name; the shell maps it to an icon
    #     order: 10,                             # ascending; ties sort by id
    #     visible_if: ->(view) { view.platform_admin? }  # optional; where authorization plugs in
    #   )
    #
    #   Partitia::Support.navigation.items(:main, context: :platform, view: self)
    #   # => the visible items, sorted
    #
    # Sections are names the shell knows (:main, :user, :console, :settings); contexts
    # say where the shell is drawn: :tenant (a tenant's app), :platform (the platform
    # console), :default (the apex, or an app without tenancy).
    class Navigation
      DEFAULT_CONTEXT = :default
      DEFAULT_ORDER = 100

      Item = Struct.new(:section, :id, :contexts, :label, :path, :icon, :order, :visible_if, keyword_init: true) do
        # The item's path in `view` (the view or controller the shell renders in).
        def path_for(view)
          path.respond_to?(:call) ? path.call(view) : path
        end

        def visible?(view)
          visible_if.nil? || visible_if.call(view) ? true : false
        end
      end

      def initialize
        @sections = {}
      end

      # Add an item, or replace the one with the same id in the section (so
      # re-registering on a code reload never duplicates it). Returns the item.
      def add(section, id, label:, path:, context: DEFAULT_CONTEXT, icon: nil, order: DEFAULT_ORDER, visible_if: nil)
        raise ArgumentError, "path must be a String or respond to #call" unless path.is_a?(String) || path.respond_to?(:call)
        raise ArgumentError, "visible_if must respond to #call" unless visible_if.nil? || visible_if.respond_to?(:call)

        item = Item.new(
          section: section.to_sym, id: id.to_sym, contexts: Array(context).map(&:to_sym).freeze,
          label: label.to_s, path: path, icon: icon&.to_s, order: Integer(order), visible_if: visible_if
        ).freeze
        (@sections[item.section] ||= {})[item.id] = item
      end

      def remove(section, id)
        @sections[section.to_sym]&.delete(id.to_sym)
      end

      # The section's items registered for `context`, sorted by order then id. With
      # `view`, only those whose visible_if passes for it.
      def items(section, context: DEFAULT_CONTEXT, view: nil)
        context = context.to_sym
        found = @sections.fetch(section.to_sym, {}).values.select { |item| item.contexts.include?(context) }
        found = found.select { |item| item.visible?(view) } unless view.nil?
        found.sort_by { |item| [ item.order, item.id.to_s ] }
      end

      def sections
        @sections.keys
      end

      def clear
        @sections.clear
        self
      end
    end

    def self.navigation
      @navigation ||= Navigation.new
    end
  end
end
