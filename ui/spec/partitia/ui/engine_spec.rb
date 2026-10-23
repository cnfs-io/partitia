require "rails_helper"

RSpec.describe Partitia::Ui::Engine do
  it "registers with partitia-support (ARCHITECTURE §3, Q6)" do
    expect(Partitia::Support.plugins).to include(described_class)
  end

  it "gives the host's Tailwind its sources through tailwindcss-rails' engines support" do
    css = described_class.root.join("app/assets/tailwind/partitia_ui/engine.css")

    expect(described_class.engine_name).to eq("partitia_ui")
    expect(css.read).to include(%(@source "../../../components/partitia/ui";), %(@source "../../../views/partitia/ui";))
  end

  it "eager loads its screens as Partitia::Ui::Views and the host's RubyUI components" do
    expect { Rails.autoloaders.main.eager_load }.not_to raise_error
    expect(Partitia::Ui::Views::Tenants::Index.ancestors).to include(Partitia::Ui::View, Phlex::HTML)
    expect(RubyUI::Button.ancestors).to include(RubyUI::Base)
  end

  it "uses the host's RubyUI components (the app owns their source)" do
    file = RubyUI::Button.instance_method(:initialize).source_location.first

    expect(file).to eq(Rails.root.join("app/components/ruby_ui/button/button.rb").to_s)
  end

  it "ships no layout, no ERB screens and no front-end gems (ADR 0008)" do
    expect(Dir[described_class.root.join("app/views/**/*.erb")]).to be_empty
    deps = Gem.loaded_specs.fetch("partitia-ui").dependencies.map(&:name)
    expect(deps).not_to include("turbo-rails", "stimulus-rails", "importmap-rails", "tailwindcss-rails")
  end
end
