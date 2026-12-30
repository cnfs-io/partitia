# Home's panels, each loaded into its Turbo Frame after the page (its skeleton meanwhile): the
# items waiting on the person, the open questions, the latest reports of a space
class PanelsController < ApplicationController
  LIMIT = 5

  def show
    place = Place.parse(params[:at].to_s) || raise(Anfs::Model::RecordNotFound, "no place")
    records = case params[:panel]
    when "waiting" then Records.items(place.space).select { it.needs == "person" && %w[draft ready].include?(it.state) }.sort_by { it.created_at.to_s }.reverse
    when "questions" then Records.questions(place.space, "open")
    when "reports" then Records.documents(place.space).select(&:report?).sort_by { it.day || Date.new }.reverse
    end
    render Views::Home::Panel.new(panel: params[:panel], place:, records:, limit: LIMIT), layout: false
  rescue *Records::ERRORS => e
    render Views::Home::Panel.new(panel: params[:panel], place:, records: nil, limit: LIMIT, error: e), layout: false
  end
end
