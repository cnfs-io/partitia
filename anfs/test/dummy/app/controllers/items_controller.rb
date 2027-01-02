# A space's items (dsm item list: filtered, sorted and paged here, ItemList) and one item (dsm item show:
# its body as Markdown, its questions); under the write grant, its state
class ItemsController < PlaceController
  def index
    list = ItemList.new(Records.items(space), params)
    render Views::Items::Index.new(place: current_place, list:)
  rescue *Records::ERRORS => e
    raise unless store_missing?(e)

    render Views::Items::Index.new(place: current_place, list: ItemList.new([], {}), missing: e)
  end

  def show
    item = find_item
    questions = Question.where(space:, item: item.id)
    render Views::Items::Show.new(place: current_place, item:, questions:, writable: anfs_writable?)
  end

  # Its state, saved (dsm item update; Refused before any request under read); what dsm refuses is said
  # in the flash
  def state
    state = params[:state].to_s
    raise ActionController::BadRequest, "not a state: #{state}" unless Records::ITEM_STATES.include?(state)

    Partitia::Anfs.writable!("dsm.item.update")
    item = find_item
    item.state = state
    flash = item.save ? { notice: "#{item.id} is #{state}" } : { alert: item.errors.full_messages.to_sentence }
    ReadCache.clear
    redirect_to current_place.path("items", item.id), **flash, status: :see_other
  end

  private

  # dsm item show reads a unit by the same ref: an item is what the page shows
  def find_item
    id = current_place.rest.first
    Anfs::Model::Dsm::Item.find(id, space:).tap do |item|
      raise Anfs::Model::RecordNotFound, "#{id} in #{space} is a #{item.type}, not an item" if item.type.present? && item.type != "item"
    end
  end
end
