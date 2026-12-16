require "test_helper"

class Partitia::Support::SystemPageTest < ActiveSupport::TestCase
  # respond_to's format collector: html first (as Rails picks for */*), then any.
  Format = Struct.new(:client) do
    def html
      yield if client == :html
    end

    def any
      yield unless client == :html
    end
  end

  # The controller API the mixin uses, recorded: respond_to (html first, as Rails
  # picks for */*), template_exists? and render.
  class Controller
    include Partitia::Support::SystemPage

    attr_reader :rendered
    attr_accessor :host_templates, :client

    def initialize
      @host_templates = []
      @client = :html
    end

    def page(...) = render_system_page(...)

    def respond_to
      yield(Format.new(client))
    end

    def template_exists?(name) = host_templates.include?(name)

    def render(**options)
      @rendered = options
    end
  end

  setup { @controller = Controller.new }

  test "renders the built-in plain HTML page, escaped, with no layout or stylesheet" do
    @controller.page("partitia/x/page", status: :not_found, title: "Gone <b>", message: "Nothing at a&b")

    html = @controller.rendered[:html]

    assert_equal :not_found, @controller.rendered[:status]
    assert html.start_with?("<!DOCTYPE html>"), html
    [ "<title>Gone &lt;b&gt;</title>", "<h1>Gone &lt;b&gt;</h1>", "<p>Nothing at a&amp;b</p>" ].each do |fragment|
      assert_includes html, fragment
    end
    [ "<link", "<style", "class=" ].each { |fragment| refute_includes html, fragment }
  end

  test "adds a link when given one" do
    @controller.page("partitia/x/page", status: :not_found, title: "t", message: "m", link: { text: "Home", href: "http://example.com/" })

    assert_includes @controller.rendered[:html], %(<a href="http://example.com/">Home</a>)
  end

  test "renders the host's view at the same path, without a layout, with the strings as locals" do
    @controller.host_templates << "partitia/x/page"

    @controller.page("partitia/x/page", status: :service_unavailable, title: "t", message: "m", name: "acme")

    rendered = @controller.rendered

    assert_equal({ template: "partitia/x/page", layout: false, status: :service_unavailable },
                 rendered.slice(:template, :layout, :status))
    assert_equal({ title: "t", message: "m", name: "acme" }, rendered[:locals].slice(:title, :message, :name))
  end

  test "renders the same through SystemPage.render, for a controller that does not include it" do
    bare = Class.new(Controller) { define_method(:page) { |*a, **k| Partitia::Support::SystemPage.render(self, *a, **k) } }.new

    bare.page("partitia/x/page", status: :not_found, title: "t", message: "m")

    assert_includes bare.rendered[:html], "<h1>t</h1>"
  end

  test "answers a non-HTML client with the message as plain text" do
    @controller.client = :json

    @controller.page("partitia/x/page", status: :not_found, title: "t", message: "m")

    assert_equal({ plain: "m", status: :not_found, content_type: "text/plain" }, @controller.rendered)
  end
end
