# The documents of a space's docs store (dsm document): every kind, or ?kind[]=adr (Decisions)
class DocumentList < RecordList
  facet :kind, label: "Kind"
  facet :unit, label: "Unit", search: true, read: ->(document) { document.unit_id }
  facet :status, label: "Status"

  search :title, :path, :description

  sort(:title) { it.title.to_s.downcase }
  sort(:kind, &:kind)
  sort(:unit, &:unit_id)
  sort(:updated, &:day)
  default_sort :updated, "desc"
end
