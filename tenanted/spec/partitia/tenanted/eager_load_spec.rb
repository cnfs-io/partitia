require "rails_helper"

# The dummy eager-loads only when CI is set; this checks Zeitwerk in every run.
RSpec.describe Partitia::Tenanted::Engine do
  it "eager loads its app/ without a Zeitwerk error" do
    expect { Rails.application.eager_load! }.not_to raise_error
  end
end
