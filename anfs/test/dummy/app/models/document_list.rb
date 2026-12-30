# The documents of a space's docs store (dsm doc): every type, or ?type[]=adr (Decisions)
class DocumentList < RecordList
  facet :type, label: "Type"
  facet :unit, label: "Unit", search: true, read: ->(document) { document.unit_id }
  facet :status, label: "Status"

  search :title, :path, :description

  sort(:title) { it.title.to_s.downcase }
  sort(:type, &:type)
  sort(:unit, &:unit_id)
  sort(:updated, &:day)
  default_sort :updated, "desc"
end
