require "rails_helper"

# Host fields on an engine's screens: the host declares, by model name, which of its columns
# the show and form screens display; a screen on Partitia::Ui::View reads them in its slots
RSpec.describe Partitia::Ui::HostFields do
  after { described_class.reset! }

  let(:model) do
    stub_const("HostFieldsSpec::Contact", Class.new do
      include ActiveModel::Model
      include ActiveModel::Attributes
      attribute :name, :string
      attribute :lgat_referral_source, :string
      def enrolled? = true
    end)
  end
  let(:subclass) { stub_const("HostFieldsSpec::Vip", Class.new(model)) }
  let(:contact) { model.new(name: "Ada", lgat_referral_source: "web") }

  before do
    Partitia::Ui.host_fields "HostFieldsSpec::Contact",
                             show: [ :lgat_referral_source, { lgat_enrolled: ->(record) { record.enrolled? ? "Yes" : "No" } } ],
                             form: [ :lgat_referral_source, { lgat_notes: :textarea } ]
  end

  it "gives a record's show fields as label and value, labels from the model's i18n" do
    expect(described_class.show(contact)).to eq([ [ "Lgat referral source", "web" ], [ "Lgat enrolled", "Yes" ] ])
  end

  it "gives a model's form fields with their input types, and the names to permit" do
    expect(described_class.form(model)).to eq([ described_class::Field.new(name: :lgat_referral_source, type: :text),
                                                described_class::Field.new(name: :lgat_notes, type: :textarea) ])
    expect(described_class.permitted(model)).to eq(%i[lgat_referral_source lgat_notes])
  end

  it "falls back to the superclass's (STI)" do
    expect(described_class.permitted(subclass)).to eq(%i[lgat_referral_source lgat_notes])
  end

  it "gives none for a model the host didn't declare" do
    expect(described_class.show(Struct.new(:x).new(1))).to eq([])
  end

  it "refuses a class (names only), an unknown input type and a non-callable value" do
    expect { Partitia::Ui.host_fields(model, show: [ :x ]) }.to raise_error(ArgumentError, /model's name/)
    expect { Partitia::Ui.host_fields("X", form: [ { x: :colour } ]) }.to raise_error(ArgumentError, /not one of/)
    expect { Partitia::Ui.host_fields("X", show: [ { x: "y" } ]) }.to raise_error(ArgumentError, /callable/)
  end

  it "reaches a screen built on Partitia::Ui::View through its slots" do
    view = Class.new(Partitia::Ui::View) do
      def initialize(record) = @record = record

      def view_template
        dl { host_show_fields(@record).each { |label, value| dt { label } ; dd { value } } }
        host_form_fields(@record).each { |field| input(name: field.name.to_s, data: { type: field.type }) }
      end
    end
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create
    page = Nokogiri::HTML(controller.view_context.render(view.new(contact)))

    expect(page.css("dt").map(&:text)).to eq([ "Lgat referral source", "Lgat enrolled" ])
    expect(page.css("dd").map(&:text)).to eq(%w[web Yes])
    expect(page.css("input").map { |i| [ i["name"], i["data-type"] ] }).to eq([ %w[lgat_referral_source text], %w[lgat_notes textarea] ])
  end
end
