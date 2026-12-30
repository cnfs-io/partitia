# Where a request is in anfs's tree, read from its path as anfs's own ui reads it (anfs-r569a,
# its organization_routes.rb): /<org>/<space path>/<resource>/<rest>. Segment by segment, a
# segment that is a resource's name ends the space path; every other one is a space under the one
# before it. /anfs is the organisation's Home (its root space, anfs), /anfs/items the root space's
# items, /anfs/marketing a sub-space, /anfs/marketing/items its items.
#
#   Place.parse("/anfs/marketing/items/anfs-x1")
#   # => org "anfs", space "anfs/marketing", resource "items", rest ["anfs-x1"]
class Place < Data.define(:org, :segments, :resource, :rest)
  # The resource names that end a space path (wsm new refuses them as space names)
  RESOURCES = %w[spaces items questions documents reports].freeze

  def self.parse(path)
    org, *parts = path.to_s.split("/").reject(&:empty?).map { CGI.unescape(it) }
    return nil if org.blank?

    at = parts.index { RESOURCES.include?(it) }
    segments = at ? parts[0...at] : parts
    resource = at && parts[at]
    new(org:, segments:, resource:, rest: at ? parts[(at + 1)..] : [])
  end

  # The wsm space the place is in: the org's root space, or the sub-space's org/path
  def space = [ org, *segments ].join("/")

  def root? = segments.empty?

  # The path of a resource of this space (nil: the space's own page), and below it
  def path(resource = nil, *rest)
    "/" + [ org, *segments, resource, *rest ].compact.map { CGI.escape(it.to_s).gsub("%2F", "/") }.join("/")
  end

  # The same place's page for another space of the organisation (a wsm space name)
  def self.for_space(name, resource = nil, *rest)
    org, *segments = name.to_s.split("/")
    new(org:, segments:, resource: nil, rest: []).path(resource, *rest)
  end

  # The places above and at this one: [[label, path], ...], the org first
  def trail
    [ [ org, path_for([]) ] ] + segments.each_index.map { |i| [ segments[i], path_for(segments[0..i]) ] }
  end

  private

  def path_for(segs) = "/" + [ org, *segs ].join("/")
end
