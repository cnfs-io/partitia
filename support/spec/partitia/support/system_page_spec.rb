require "spec_helper"

# respond_to's format collector: html first (as Rails picks for */*), then any.
SystemPageSpecFormat = Struct.new(:client) do
  def html
    yield if client == :html
  end

  def any
    yield unless client == :html
  end
end

RSpec.describe Partitia::Support::SystemPage do
  # The controller API the mixin uses, recorded: respond_to (html first, as Rails
  # picks for */*), template_exists? and render.
  let(:controller_class) do
    Class.new do
      include Partitia::Support::SystemPage

      attr_reader :rendered
      attr_accessor :host_templates, :client

      def initialize
        @host_templates = []
        @client = :html
      end

      def page(...) = render_system_page(...)

      def respond_to
        yield(SystemPageSpecFormat.new(client))
      end

      def template_exists?(name) = host_templates.include?(name)

      def render(**options)
        @rendered = options
      end
    end
  end

  let(:controller) { controller_class.new }

  it "renders the built-in plain HTML page, escaped, with no layout or stylesheet" do
    controller.page("partitia/x/page", status: :not_found, title: "Gone <b>", message: "Nothing at a&b")

    html = controller.rendered[:html]
    expect(controller.rendered[:status]).to eq(:not_found)
    expect(html).to start_with("<!DOCTYPE html>")
    expect(html).to include("<title>Gone &lt;b&gt;</title>", "<h1>Gone &lt;b&gt;</h1>", "<p>Nothing at a&amp;b</p>")
    expect(html).not_to include("<link", "<style", "class=")
  end

  it "adds a link when given one" do
    controller.page("partitia/x/page", status: :not_found, title: "t", message: "m", link: { text: "Home", href: "http://example.com/" })

    expect(controller.rendered[:html]).to include(%(<a href="http://example.com/">Home</a>))
  end

  it "renders the host's view at the same path, without a layout, with the strings as locals" do
    controller.host_templates << "partitia/x/page"

    controller.page("partitia/x/page", status: :service_unavailable, title: "t", message: "m", name: "acme")

    expect(controller.rendered).to include(template: "partitia/x/page", layout: false, status: :service_unavailable)
    expect(controller.rendered[:locals]).to include(title: "t", message: "m", name: "acme")
  end

  it "renders the same through SystemPage.render, for a controller that does not include it" do
    bare = Class.new(controller_class) { define_method(:page) { |*a, **k| Partitia::Support::SystemPage.render(self, *a, **k) } }.new

    bare.page("partitia/x/page", status: :not_found, title: "t", message: "m")

    expect(bare.rendered[:html]).to include("<h1>t</h1>")
  end

  it "answers a non-HTML client with the message as plain text" do
    controller.client = :json

    controller.page("partitia/x/page", status: :not_found, title: "t", message: "m")

    expect(controller.rendered).to eq(plain: "m", status: :not_found, content_type: "text/plain")
  end
end
