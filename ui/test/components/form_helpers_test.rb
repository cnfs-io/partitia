require "test_helper"

module FormHelpersTestModels
  class Deal
    include ActiveModel::Model
    include ActiveModel::Attributes
    attribute :name, :string
    attribute :amount, :decimal
    attribute :ratio, :float
    attribute :close_on, :date
    attribute :stage, :string
    attribute :notes, :string

    def self.model_name = ActiveModel::Name.new(self, nil, "Deal")
  end
end

# The form fields and view helpers a screen on Partitia::Ui::View shares (an engine's base
# gives only its i18n_scope)
class Partitia::Ui::FormHelpersTest < ActiveSupport::TestCase
  Deal = FormHelpersTestModels::Deal

  def render_view(i18n_scope: nil, &template)
    view = Class.new(Partitia::Ui::View) do
      define_method(:view_template, &template)
      define_method(:i18n_scope) { i18n_scope } if i18n_scope
    end
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create
    Nokogiri::HTML(controller.view_context.render(view.new))
  end

  setup do
    @deal = Deal.new(name: "Acme", amount: BigDecimal("1000"), ratio: 0.5, close_on: Date.new(2026, 12, 31), stage: "won", notes: "Call back")
  end

  test "draws a labelled input named for the record, with plain decimals, a Float and ISO dates" do
    deal = @deal
    page = render_view do
      text_field(deal, :name, required: true)
      text_field(deal, :amount, type: :number, step: "0.01")
      text_field(deal, :ratio, type: :number)
      text_field(deal, :close_on, type: :date, hint: "When it closes")
    end

    assert_equal %w[deal_name deal_amount deal_ratio deal_close_on], page.css("label").map { |l| l["for"] }
    assert_equal [ "deal[name]", "deal[amount]", "deal[ratio]", "deal[close_on]" ], page.css("input").map { |i| i["name"] }
    assert_equal %w[Acme 1000 0.5 2026-12-31], page.css("input").map { |i| i["value"] }
    assert page.at_css("#deal_name")["required"]
    assert_equal "0.01", page.at_css("#deal_amount")["step"]
    assert_nil page.at_css("#deal_name")["step"]
    assert_equal "When it closes", page.at_css("p.text-xs").text
  end

  test "keeps a decimal's fraction and takes a given id and name" do
    @deal.amount = BigDecimal("1234.50")
    deal = @deal
    page = render_view { text_field(deal, :amount, id: "quick_amount", name: "amount") }

    assert_equal [ "quick_amount", "amount", "1234.5" ], page.at_css("input").then { |i| [ i["id"], i["name"], i["value"] ] }
    assert_equal "quick_amount", page.at_css("label")["for"]
  end

  test "marks an invalid field and lists the record's errors" do
    @deal.errors.add(:name, :blank)
    deal = @deal
    page = render_view do
      form_errors(deal)
      text_field(deal, :name)
    end

    assert_includes page.at_css("#form_errors").text, "1 thing to fix"
    assert_equal [ "Name can't be blank" ], page.css("#form_errors li").map(&:text)
    assert_equal "true", page.at_css("#deal_name")["aria-invalid"]
    assert_includes page.at_css("#deal_name")["class"], "border-destructive"
    assert_equal "Can't be blank", page.at_css("p.text-destructive").text
  end

  test "draws nothing for a valid record's errors" do
    deal = @deal

    assert_nil render_view { form_errors(deal) }.at_css("#form_errors")
  end

  test "draws a full-width select with the current choice and a blank, and a text area" do
    deal = @deal
    page = render_view do
      select_field(deal, :stage, [ %w[open Open], %w[won Won] ], blank: "None")
      text_area(deal, :notes, rows: 3)
    end

    assert_equal "[&>div]:w-full", page.at_css("select").ancestors("div").map { |d| d["class"] }.find { |c| c&.include?("w-full") }
    assert_equal [ [ "", "None" ], %w[open Open], %w[won Won] ], page.css("option").map { |o| [ o["value"], o.text ] }
    assert_equal "won", page.at_css("option[selected]")["value"]
    assert_equal [ "deal[notes]", "3", "Call back" ], page.at_css("textarea").then { |t| [ t["name"], t["rows"], t.text ] }
  end

  test "draws save and cancel, a delete button and filter pills in the screen's words" do
    page = render_view do
      form_actions(cancel: "/deals")
      delete_button("/deals/1", confirm: "Sure?")
      filter_pills(current: "won", options: [ [ nil, "All", "/deals" ], [ "won", "Won", "/deals?stage=won" ] ])
    end

    assert_equal %w[Save Delete], page.css("button[type=submit]").map(&:text)
    assert_equal "Cancel", page.at_css("a[href='/deals']:not([class*=rounded-full])").text
    form = page.at_css("form[action='/deals/1']")

    assert_equal [ "delete", "Sure?" ], [ form.at_css("input[name=_method]")["value"], form["data-turbo-confirm"] ]
    assert_equal "Filter", page.at_css("nav")["aria-label"]
    assert_equal [ [ "All", nil ], [ "Won", "page" ] ], page.css("nav a").map { |a| [ a.text, a["aria-current"] ] }
  end

  test "takes its words from the screen's i18n_scope" do
    I18n.backend.store_translations(:en, form_helpers_test: { form: { save: "Keep", cancel: "Back" }, delete: "Remove", filter: "Show" })
    page = render_view(i18n_scope: "form_helpers_test") do
      form_actions(cancel: "/")
      delete_button("/x", confirm: "?")
      filter_pills(current: nil, options: [])
    end

    assert_equal %w[Keep Remove], page.css("button[type=submit]").map(&:text)
    assert_equal "Back", page.at_css("a[href='/']").text
    assert_equal "Show", page.at_css("nav")["aria-label"]
  end

  test "gives a long date, nil for none, and a muted dash" do
    page = render_view do
      span(id: "on") { date(Date.new(2026, 12, 31)) }
      span(id: "none") { date(nil).inspect }
      muted
    end

    assert_equal I18n.l(Date.new(2026, 12, 31), format: :long), page.at_css("#on").text
    assert_equal "nil", page.at_css("#none").text
    assert_equal "—", page.at_css("span.text-muted-foreground").text
  end
end
