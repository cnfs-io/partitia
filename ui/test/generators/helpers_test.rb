require "test_helper"
require "rails/generators"
require "partitia/ui/generators/helpers"

# The shared helpers of installers whose engine has screens (partitia-ui's, appwork's).
class Partitia::Ui::Generators::HelpersTest < ActiveSupport::TestCase
  class Probe < Rails::Generators::Base
    include Partitia::Ui::Generators::Helpers

    no_commands do
      def generated = (@generated ||= [])

      def generate_ruby_ui_components(names, engine:) = generated << [ names, engine ]

      public :add_ruby_ui_components, :add_tailwind_sources, :left
    end
  end

  setup { @root = Pathname.new(Dir.mktmpdir) }
  teardown { FileUtils.rm_rf(@root) }

  def probe = @probe ||= Probe.new([], {}, destination_root: @root.to_s)

  def quietly(&) = capture_io(&).first

  def entry = @root.join("app/assets/tailwind/application.css")

  test "RubyUI components: only the missing ones, through ruby_ui:component" do
    @root.join("config/initializers").mkpath
    @root.join("config/initializers/ruby_ui.rb").write("")
    @root.join("app/components/ruby_ui/badge").mkpath

    quietly { probe.add_ruby_ui_components(%w[Badge Button], engine: "appwork:crm") }

    assert_equal [ [ %w[Button], "appwork:crm" ] ], probe.generated
  end

  test "RubyUI components: without RubyUI set up, leaves partitia:ui:install" do
    quietly { probe.add_ruby_ui_components(%w[Badge], engine: "appwork:crm") }

    assert_empty probe.generated
    assert_match(/partitia:ui:install.*Badge/, probe.left.first)

    quietly { probe.add_ruby_ui_components(%w[Badge], engine: "partitia:ui", require_setup: false) }

    assert_equal [ [ %w[Badge], "partitia:ui" ] ], probe.generated
  end

  test "Tailwind sources: an @import after tailwindcss's, once" do
    entry.dirname.mkpath
    entry.write(%(@import "tailwindcss";\n\nbody {}\n))

    2.times { quietly { probe.add_tailwind_sources("appwork_crm", label: "appwork-crm") } }

    css = entry.read

    assert_equal 1, css.scan(%(@import "../builds/tailwind/appwork_crm";)).size
    assert_operator css.index("appwork_crm"), :>, css.index(%(@import "tailwindcss"))
    assert_includes css, "/* appwork-crm's classes"
  end

  test "Tailwind sources: without the app's Tailwind, leaves the step" do
    result = nil
    quietly { result = probe.add_tailwind_sources("appwork_crm", label: "appwork-crm") }

    refute result
    assert_match(/Tailwind: appwork-crm's screens need the app's/, probe.left.first)
  end
end
