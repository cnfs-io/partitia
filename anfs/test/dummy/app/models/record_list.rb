# A list page's records, filtered and sorted in memory from the request's params, paged with pagy
# (Pagy::Offset, pagy 43, as anfs's own ui pages: anfs-gptfs Q18), with
# each facet's counts (over the records the other filters leave), as anfs's lists filter (its
# Anfs::Facets): dsm's lists are a few hundred rows, read whole. Only declared params are read,
# only Strings, a choice only when it is among the values; sorts by declared keys only.
#
#   list = ItemList.new(items, params)
#   list.records       # this page's
#   list.facet(:state) # [[value, count, selected?], ...]
require "pagy/classes/request"

class RecordList
  PER_PAGE = 50

  Facet = Data.define(:key, :label, :read, :default, :search, :order)

  class << self
    def facets = @facets ||= []
    def sorts = @sorts ||= {}

    # A filter by one attribute's values (checkboxes, ?key[]=a&key[]=b); default: the values
    # selected when the param is absent; order: the values' order (else alphabetical)
    def facet(key, label:, read: key, default: [], search: false, order: nil)
      facets << Facet.new(key:, label:, read:, default:, search:, order:)
    end

    # A sort key and how to read it; nil sorts last whichever the direction
    def sort(key, &read) = sorts[key.to_s] = read

    def default_sort(key = nil, direction = "asc")
      key ? @default_sort = [ key.to_s, direction ] : @default_sort
    end

    # What the search box matches: the attributes it reads
    def search(*attributes) = attributes.empty? ? @search : @search = attributes
  end

  attr_reader :all, :params

  def initialize(records, params)
    @all = Array(records)
    @params = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
    @params = @params.with_indifferent_access
  end

  # The search box's term
  def q = string(:q)

  # The values selected in a facet (the default when its param is absent; an empty selection is all)
  def selected(key)
    facet = self.class.facets.find { it.key == key }
    return facet.default unless params.key?(key)

    Array(params[key]).grep(String).reject(&:blank?) & values(facet)
  end

  # [[value, count, selected?], ...] in the order the facet's values sort, counts over the records
  # the other filters leave
  def facet(key)
    facet = self.class.facets.find { it.key == key }
    chosen = selected(key)
    counts = filtered(except: key).map { read(it, facet.read) }.flat_map { Array(it) }.compact.tally
    (values(facet) | chosen).map { [ it, counts.fetch(it, 0), chosen.include?(it) ] }
  end

  def facets = self.class.facets

  def results = @results ||= sorted(filtered)

  def total = results.size

  # pagy's page of the results: the one asked, within the pages there are (a nonsense one the first).
  # Its links are the list's own (to_query): pagy is given an empty request, for its series
  def pagy
    @pagy ||= begin
      last = Pagy::Offset.new(count: total, limit: PER_PAGE).last
      request = Pagy::Request.new(request: { base_url: "", path: "", params: {} })
      Pagy::Offset.new(count: total, limit: PER_PAGE, page: string(:page).to_i.clamp(1, last), request:)
    end
  end

  def page = pagy.page

  def pages = pagy.last

  def records = results[pagy.offset, pagy.limit] || []

  # The page numbers to show, :gap between runs (pagy's series: 1 … 4 5 6 … 10; the current one a String)
  def series = pagy.data_hash(data_keys: [ :series ]).fetch(:series)

  def sort_key = self.class.sorts.key?(string(:sort)) ? string(:sort) : self.class.default_sort&.first

  def direction
    return string(:direction) if %w[asc desc].include?(string(:direction)) && self.class.sorts.key?(string(:sort))

    self.class.default_sort&.last || "asc"
  end

  # Whether anything differs from the defaults (the Clear link)
  def filtered? = q.present? || facets.any? { params.key?(it.key) && selected(it.key).sort != it.default.sort }

  # The params a link keeps (the filters), with changes
  def to_query(**changes)
    keep = params.slice(:q, :sort, :direction, *facets.map(&:key)).merge(changes.stringify_keys)
    keep.reject { |_k, v| v.blank? && !v.is_a?(Array) }.to_query
  end

  private

  def string(key) = params[key].is_a?(String) ? params[key].strip : nil

  def values(facet)
    found = all.map { read(it, facet.read) }.flat_map { Array(it) }.compact.uniq
    facet.order ? found.sort_by { [ facet.order.index(it) || facet.order.size, it.to_s ] } : found.sort_by(&:to_s)
  end

  def read(record, how) = how.respond_to?(:call) ? how.call(record) : record.public_send(how)

  def filtered(except: nil)
    list = all
    if q.present?
      term = q.downcase
      list = list.select { |r| Array(self.class.search).any? { read(r, it).to_s.downcase.include?(term) } }
    end
    facets.each do |facet|
      next if facet.key == except

      chosen = selected(facet.key)
      next if chosen.empty?

      list = list.select { (Array(read(it, facet.read)).map(&:to_s) & chosen).any? }
    end
    list
  end

  def sorted(list)
    read = self.class.sorts[sort_key]
    return list unless read

    present, missing = list.partition { !read.call(it).nil? }
    present = present.sort_by { read.call(it) }
    present.reverse! if direction == "desc"
    present + missing
  end
end
