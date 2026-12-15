module Partitia
  module Ui
    class List
      # Whose record (a belongs_to, polymorphic or not): "mine" (the list's user), "none", or
      # one of the list's owners by GlobalID. Only those owners are ever looked up.
      class OwnerFilter < Filter
        MINE = "mine".freeze
        NONE = "none".freeze

        def initialize(name, column: name, **opts)
          super(name, **opts)
          @column = column
        end

        def kind = :select

        def blank = nil

        def choices(list)
          [ ([ MINE, I18n.t("partitia_ui.list.mine") ] if list.user), [ NONE, I18n.t("partitia_ui.list.unassigned") ],
            *list.owners.map { |owner| [ owner.to_gid.to_s, list.owner_label(owner) ] } ].compact
        end

        def value(list)
          raw = list.raw(name)
          raw if raw && choices(list).any? { |value, _| value == raw }
        end

        def apply(relation, value, list)
          case value
          when nil then relation
          when MINE then relation.where(@column => list.user)
          when NONE then relation.where(@column => nil)
          else relation.where(@column => list.owners.find { |owner| owner.to_gid.to_s == value })
          end
        end
      end
    end
  end
end
