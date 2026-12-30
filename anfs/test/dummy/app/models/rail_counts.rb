# The rail's counts for a space: its items waiting on the person (needs: person, open) and its open
# questions; nil when anfs did not answer (the rail shows none)
module RailCounts
  module_function

  def for(space)
    { waiting: Records.items(space).count { it.needs == "person" && %w[draft ready].include?(it.state) },
      questions: Records.questions(space, "open").size }
  rescue *Records::ERRORS
    {}
  end
end
