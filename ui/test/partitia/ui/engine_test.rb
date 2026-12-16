require "test_helper"

class Partitia::Ui::EngineTest < ActiveSupport::TestCase
  test "keeps the engine contract (ARCHITECTURE §3, Q6)" do
    assert_includes Partitia::Ui::Engine, Partitia::Support::Engine
    assert_includes Partitia::Support.engines, Partitia::Ui::Engine
  end

  test "gives the host's Tailwind its sources through tailwindcss-rails' engines support" do
    css = Partitia::Ui::Engine.root.join("app/assets/tailwind/partitia_ui/engine.css").read

    assert_equal "partitia_ui", Partitia::Ui::Engine.engine_name
    assert_includes css, %(@source "../../../components/partitia/ui";)
    assert_includes css, %(@source "../../../views/partitia/ui";)
  end

  test "eager loads its screens as Partitia::Ui::Views and the host's RubyUI components" do
    Rails.autoloaders.main.eager_load # raises on a misnamed constant

    assert_operator Partitia::Ui::Views::Tenants::Index, :<, Partitia::Ui::View
    assert_operator Partitia::Ui::Views::Tenants::Index, :<, Phlex::HTML
    assert_operator RubyUI::Button, :<, RubyUI::Base
  end

  test "uses the host's RubyUI components (the app owns their source)" do
    file = RubyUI::Button.instance_method(:initialize).source_location.first

    assert_equal Rails.root.join("app/components/ruby_ui/button/button.rb").to_s, file
  end

  test "ships no layout, no ERB screens and no front-end gems (ADR 0008)" do
    assert_empty Dir[Partitia::Ui::Engine.root.join("app/views/**/*.erb")]
    deps = Gem.loaded_specs.fetch("partitia-ui").dependencies.map(&:name)

    assert_empty deps & %w[turbo-rails stimulus-rails importmap-rails tailwindcss-rails]
  end
end
