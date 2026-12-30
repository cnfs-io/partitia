# A space's sub-spaces (/anfs/spaces) and, outside any organisation, every space wsm knows
# (/admin/spaces)
class SpacesController < PlaceController
  skip_before_action :find_place, only: :all

  def index
    space_record
    spaces = current_organization.spaces.select { it.space.start_with?("#{space}/") }
    render Views::Spaces::Index.new(place: current_place, spaces:, title: "Spaces", scope: space)
  end

  def all
    render Views::Spaces::Index.new(place: nil, spaces: Organization.all.flat_map(&:spaces), title: "All spaces", scope: nil)
  end
end
