# The items of a space's docs store as the Items page lists them: open ones (draft, ready) unless
# the state facet says otherwise; ?needs=person is "Waiting on you"
class ItemList < RecordList
  facet :state, label: "State", default: %w[draft ready], order: Records::ITEM_STATES
  facet :kind, label: "Kind", order: Records::ITEM_KINDS
  facet :unit, label: "Unit", search: true, read: ->(item) { item.unit_id }
  facet :needs, label: "Waiting on", read: ->(item) { item.needs }

  search :id, :title

  sort(:id, &:id)
  sort(:title) { it.title.to_s.downcase }
  sort(:state) { Records::ITEM_STATES.index(it.state) }
  sort(:kind, &:kind)
  # Priority (P0 first), ties newest first; none last
  sort(:priority) { it.priority && [ it.priority, -(it.created_at&.to_date&.jd || 0) ] }
  sort(:unit, &:unit_id)
  sort(:created) { it.created_at&.to_time }
  default_sort :priority, "asc"
end
