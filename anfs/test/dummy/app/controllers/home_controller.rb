# / (the remembered organisation, else the picker) and a space's Home: /anfs (the organisation's
# root space), /anfs/marketing (a sub-space)
class HomeController < PlaceController
  skip_before_action :find_place, only: :root

  def root
    remembered = cookies[Organization::COOKIE].presence
    org = remembered && organizations.find { it.name == remembered }
    redirect_to(org ? org.path : organizations_path)
  end

  def show
    space_record
    render Views::Home::Show.new(place: current_place, organization: current_organization, space: current_organization.space(space),
                                 children: current_organization.children(space), counts: rail_counts)
  end
end
