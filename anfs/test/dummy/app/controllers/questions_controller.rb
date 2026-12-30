# The questions asked of the person in a space (dsm question; open by default) and, under the
# write grant, an answer (dsm answer)
class QuestionsController < PlaceController
  def index
    state = Question::STATES.include?(params[:state]) ? params[:state] : "open"
    questions = Records.questions(space, state)
    render Views::Questions::Index.new(place: current_place, questions:, state:, writable: anfs_writable?)
  rescue *Records::ERRORS => e
    raise unless store_missing?(e)

    render Views::Questions::Index.new(place: current_place, questions: [], state: "open", writable: false, missing: e.message)
  end

  # POST /<place>/items/<id>/questions/<Q>/answer: value (bool, select: one; multi: value[]; text)
  def answer
    item, _, id, = current_place.rest
    Partitia::Anfs.writable!("dsm.record.answer")
    question = Question.find(item, id, space:)
    value = params[:value]
    value = value == "true" if question.kind == "bool"
    value = Array(value).compact_blank if question.kind == "multi"
    question.answer(value, note: params[:note].presence)
    ReadCache.clear
    redirect_to current_place.path("items", item), notice: "#{item} #{id} answered", status: :see_other
  end
end
