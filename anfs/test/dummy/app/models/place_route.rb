# A route constraint: the request's path reads as a Place of this resource (nil: a space's own
# page) whose rest the test takes (default: none, the resource's list). The first segment must not
# be one of the app's own (Rails' /rails, the assets, the engine's /console) nor a file's
# (/favicon.ico: an organisation's name has no dot).
class PlaceRoute
  RESERVED = %w[admin assets cable console help new organizations panels rails up].freeze

  def initialize(resource, rest = ->(rest) { rest.empty? })
    @resource = resource
    @rest = rest
  end

  def matches?(request)
    place = Place.parse(request.path)
    place && !RESERVED.include?(place.org) && !place.org.include?(".") && place.resource == @resource && @rest.call(place.rest)
  end
end
