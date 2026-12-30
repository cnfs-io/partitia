# The base of an organisation's pages: the place the path reads as, its organisation (404 when wsm
# has none of that name), the rail's counts; the organisation is remembered for /
class PlaceController < ApplicationController
  before_action :find_place

  private

  attr_reader :current_place, :current_organization

  def find_place
    @current_place = Place.parse(request.path)
    @current_organization = Organization.find(current_place.org)
    cookies[Organization::COOKIE] = { value: current_organization.name, expires: 1.year, httponly: true, same_site: :lax }
  end

  def rail_counts = current_place ? (@rail_counts ||= RailCounts.for(space)) : {}

  def space = current_place.space

  # The space's own record, when wsm has it (a sub-space's path that names none: 404)
  def space_record
    current_organization.space(space) ||
      (current_place.root? ? nil : raise(Anfs::Model::RecordNotFound, "no space #{space} in #{current_organization.name}"))
  end

  # A space's docs store said no (wsm has no store for it: dsm's exit 1, its next_command wsm repo
  # list): the page's empty state, not an error page
  def store_missing?(error)
    case error
    when Anfs::SDK::NeedsTerminal, Anfs::SDK::UsedWrongly then false
    else error.is_a?(Anfs::SDK::CallFailed)
    end
  end
end
