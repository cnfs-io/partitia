# frozen_string_literal: true

RSpec.describe "Partitia::Support.production_boot_checks?" do
  around do |example|
    saved = ENV.delete("SECRET_KEY_BASE_DUMMY")
    example.run
  ensure
    saved ? ENV["SECRET_KEY_BASE_DUMMY"] = saved : ENV.delete("SECRET_KEY_BASE_DUMMY")
  end

  it "is true in production" do
    expect(Partitia::Support.production_boot_checks?("production")).to be(true)
    expect(Partitia::Support.production_boot_checks?(:production)).to be(true)
  end

  it "is false outside production" do
    expect(Partitia::Support.production_boot_checks?("development")).to be(false)
    expect(Partitia::Support.production_boot_checks?("test")).to be(false)
  end

  it "is false while assets precompile (SECRET_KEY_BASE_DUMMY, set by Rails' Dockerfile)" do
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"

    expect(Partitia::Support.production_boot_checks?("production")).to be(false)
  end

  it "is false without Rails and no environment given" do
    expect(Partitia::Support.production_boot_checks?).to be(false)
  end
end
