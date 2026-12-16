require "generators/partitia/engine/engine_generator"

RSpec.describe Partitia::Generators::EngineGenerator do
  around do |example|
    Dir.mktmpdir("partitia-engine-spec") do |dir|
      @root = dir
      FileUtils.mkdir_p(File.join(dir, ".github/workflows"))
      File.write(File.join(dir, ".github/workflows/ci.yml"), <<~YAML)
        jobs:
          lint:
            strategy:
              matrix:
                gem: [ chatter, okf ]
          test:
            strategy:
              matrix:
                gem: [ chatter, okf ]
      YAML
      File.write(File.join(dir, ".github/dependabot.yml"), <<~YAML)
        updates:
        - package-ecosystem: bundler
          directories:
            - "/chatter"
            - "/okf"
      YAML
      example.run
    end
  end

  def generate(*args)
    capture = StringIO.new
    $stdout = capture
    described_class.start(args, destination_root: @root)
  ensure
    $stdout = STDOUT
  end

  def read(path) = File.read(File.join(@root, path))

  it "makes the family's engine: catalog metadata, registered, an installer, a SQLite dummy on the registry" do
    generate("billing", "--layer", "appwork", "--tenancy", "single", "--summary", "Invoices.")
    expect(read("billing/appwork-billing.gemspec")).to include(
      'spec.name        = "appwork-billing"', 'spec.metadata["partitia.tenancy"] = "single"',
      'spec.metadata["partitia.tables"] = "none"', 'spec.add_dependency "partitia-support"', 'spec.summary     = "Invoices."'
    )
    expect(read("billing/lib/appwork/billing/engine.rb")).to include("isolate_namespace Appwork::Billing", "Partitia::Support.plugins << self")
    expect(read("billing/lib/generators/appwork/billing/install/install_generator.rb")).to include("class InstallGenerator")
    expect(read("billing/spec/dummy/config/database.yml")).to include("adapter: sqlite3", "Partitia::Support.migrations_paths[:primary]")
    expect(read("billing/spec/dummy/Procfile.dev")).to include("${PORT:-3000}")
    expect(read("billing/spec/rails_helper.rb")).to include("maintain_test_schema!")
    expect(read("billing/Gemfile")).to include('gem "partitia-support", path: "#{partitia_gems}/partitia-support"')
    expect(File).to exist(File.join(@root, "billing/spec/dummy/config/application.rb"))
    # What an engine of the family does not have
    %w[.github app/views/layouts app/assets/stylesheets test].each do |gone|
      expect(File).not_to exist(File.join(@root, "billing", gone))
    end
  end

  it "adds it to every CI matrix line and to dependabot's directories, in order" do
    generate("crm", "--layer", "appwork")
    expect(read(".github/workflows/ci.yml").scan("gem: [ chatter, crm, okf ]").size).to eq(2)
    expect(read(".github/dependabot.yml")).to include(%(    - "/chatter"\n    - "/crm"\n    - "/okf"\n))
  end

  it "makes a partitia engine with its siblings by path, and refuses what is not a name, a layer or new" do
    generate("audit", "--layer", "partitia")
    expect(read("audit/Gemfile")).to include('gem "partitia-support", path: "../support"')
    expect(read("audit/lib/partitia/audit/engine.rb")).to include("isolate_namespace Partitia::Audit")
    expect { generate("Bad-Name") }.to raise_error(SystemExit).or output(/not an engine name/).to_stderr
    expect { generate("x", "--layer", "other") }.to raise_error(SystemExit).or output(/--layer is partitia or appwork/).to_stderr
    expect { generate("audit", "--layer", "partitia") }.to output(/already there/).to_stderr
  end
end
