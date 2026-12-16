require "test_helper"

module HostFieldsTestModels
  class Contact
    include ActiveModel::Model
    include ActiveModel::Attributes
    attribute :name, :string
    attribute :lgat_referral_source, :string
    def enrolled? = true
  end

  class Vip < Contact; end
end

# Host fields on an engine's screens: the host declares, by model name, which of its columns
# the show and form screens display; a screen on Partitia::Ui::View reads them in its slots
class Partitia::Ui::HostFieldsTest < ActiveSupport::TestCase
  HostFields = Partitia::Ui::HostFields
  MODEL = HostFieldsTestModels::Contact

  setup do
    Partitia::Ui.host_fields "HostFieldsTestModels::Contact",
                             show: [ :lgat_referral_source, { lgat_enrolled: ->(record) { record.enrolled? ? "Yes" : "No" } } ],
                             form: [ :lgat_referral_source, { lgat_notes: :textarea } ]
    @contact = MODEL.new(name: "Ada", lgat_referral_source: "web")
  end

  teardown { HostFields.reset! }

  test "gives a record's show fields as label and value, labels from the model's i18n" do
    assert_equal [ [ "Lgat referral source", "web" ], [ "Lgat enrolled", "Yes" ] ], HostFields.show(@contact)
  end

  test "gives a model's form fields with their input types, and the names to permit" do
    assert_equal [ HostFields::Field.new(name: :lgat_referral_source, type: :text),
                   HostFields::Field.new(name: :lgat_notes, type: :textarea) ], HostFields.form(MODEL)
    assert_equal %i[lgat_referral_source lgat_notes], HostFields.permitted(MODEL)
  end

  test "falls back to the superclass's (STI)" do
    assert_equal %i[lgat_referral_source lgat_notes], HostFields.permitted(HostFieldsTestModels::Vip)
  end

  test "gives none for a model the host didn't declare" do
    assert_equal [], HostFields.show(Struct.new(:x).new(1))
  end

  test "refuses a class (names only), an unknown input type and a non-callable value" do
    assert_raises(ArgumentError, match: /model's name/) { Partitia::Ui.host_fields(MODEL, show: [ :x ]) }
    assert_raises(ArgumentError, match: /not one of/) { Partitia::Ui.host_fields("X", form: [ { x: :colour } ]) }
    assert_raises(ArgumentError, match: /callable/) { Partitia::Ui.host_fields("X", show: [ { x: "y" } ]) }
  end

  test "reaches a screen built on Partitia::Ui::View through its slots" do
    view = Class.new(Partitia::Ui::View) do
      def initialize(record) = @record = record

      def view_template
        dl { host_show_fields(@record).each { |label, value| dt { label } ; dd { value } } }
        host_form_fields(@record).each { |field| input(name: field.name.to_s, data: { type: field.type }) }
      end
    end
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create
    page = Nokogiri::HTML(controller.view_context.render(view.new(@contact)))

    assert_equal [ "Lgat referral source", "Lgat enrolled" ], page.css("dt").map(&:text)
    assert_equal %w[web Yes], page.css("dd").map(&:text)
    assert_equal [ %w[lgat_referral_source text], %w[lgat_notes textarea] ], page.css("input").map { |i| [ i["name"], i["data-type"] ] }
  end
end
