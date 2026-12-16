require "test_helper"
require_relative "../../lib/generators/partitia/support/install/database_yml"

class Partitia::Support::Generators::DatabaseYmlTest < ActiveSupport::TestCase
  ENVS = %w[development test production].freeze
  LINE = Partitia::Support::Generators::DatabaseYml::LINE

  def fixture(name) = File.read(File.expand_path("../fixtures/database_yml/#{name}", __dir__))

  def points_for(content, envs = ENVS) = Partitia::Support::Generators::DatabaseYml.new(content).points(envs).to_h { |p| [ p.env, p ] }

  def point_for(content, env) = Partitia::Support::Generators::DatabaseYml.new(content).points([ env ]).first

  def anchor_line(content, point) = content.lines[point.line_index]

  test "fresh sqlite database.yml: anchors the flat development and test blocks on their database: line" do
    content = fixture("sqlite.yml")
    points = points_for(content)

    assert_equal "  database: storage/development.sqlite3\n", anchor_line(content, points["development"])
    assert_equal "  ", points["development"].indent
    assert_equal "  database: storage/test.sqlite3\n", anchor_line(content, points["test"])
  end

  test "fresh sqlite database.yml: anchors production on primary: only, at primary's indent" do
    content = fixture("sqlite.yml")
    points = points_for(content)

    assert_equal "    database: storage/production.sqlite3\n", anchor_line(content, points["production"])
    assert_equal "    ", points["production"].indent
  end

  test "postgresql multi-database production (anchored primary:): does not depend on sqlite filenames" do
    content = fixture("postgresql.yml")
    points = points_for(content)

    assert_equal [ :inject ] * 3, points.values.map(&:status)
    assert_equal "  database: app_development\n", anchor_line(content, points["development"])
    assert_equal "    database: app_production\n", anchor_line(content, points["production"])
  end

  test "reports an environment already wired as present" do
    content = fixture("sqlite.yml").sub("  database: storage/test.sqlite3\n", "\\0  #{LINE}\n")

    assert_equal :present, points_for(content)["test"].status
  end

  test "does not count another database's migrations_paths (cache:) as primary's" do
    assert_equal :inject, points_for(fixture("sqlite.yml"))["production"].status
  end

  test "falls back to the block's last key when database: is commented out" do
    content = <<~YAML
      default: &default
        adapter: sqlite3
      development:
        <<: *default
        database: storage/development.sqlite3
      test:
        <<: *default
        database: storage/test.sqlite3
      production:
        primary:
          <<: *default
          # database: path/to/persistent/storage/production.sqlite3
        cache:
          <<: *default
    YAML
    point = points_for(content)["production"]

    assert_equal :inject, point.status
    assert_equal "    <<: *default\n", anchor_line(content, point)
  end

  test "counts an environment that reads the registry for other scopes (tenanted's planes) as wired" do
    content = <<~YAML
      development:
        global:
          database: storage/development.sqlite3
          migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:global) %>
        tenant:
          database: storage/development/%{tenant}.sqlite3
          migrations_paths: <%= Partitia::Support.migrations_paths_yaml(:tenant) %>
          tenanted: true
    YAML
    assert_equal :present, point_for(content, "development").status
  end

  test "accepts a url: in place of database:" do
    content = "production:\n  adapter: postgresql\n  url: <%= ENV['DATABASE_URL'] %>\n  pool: 5\n"

    assert_equal 2, point_for(content, "production").line_index
  end

  test "manual: says so for a missing environment" do
    point = point_for("development:\n  database: d\n", "test")

    assert_equal :manual, point.status
    assert_includes point.message, "no `test:` block"
    assert_includes point.message, LINE
  end

  test "manual: says so for a multi-database block without primary:" do
    point = point_for("production:\n  main:\n    database: a\n  cache:\n    database: b\n", "production")

    assert_equal :manual, point.status
    assert_includes point.message, "primary:"
  end

  test "manual: never rewrites a different migrations_paths the host set" do
    point = point_for("development:\n  database: d\n  migrations_paths: db/other\n", "development")

    assert_equal :manual, point.status
    assert_includes point.message, "already sets migrations_paths (line 3)"
  end

  test "manual: says so for an empty environment" do
    assert_equal :manual, point_for("development:\ntest:\n  database: t\n", "development").status
  end
end
