require "test_helper"
require "rake"
require "tmpdir"
require "fileutils"

# The `partitia:tenanted:install:global_migrations` rake task.
#
# The task copies GLOBAL migrations (the non-standard db/global_migrate scope
# that Rails' own install:migrations tasks don't see) from every registered
# engine's Partitia::Support.migrations_paths[:global] into the host's
# db/global_migrate. Here we drive both the source (a controlled fixture dir)
# and the destination (a tmpdir) so the real dummy tree is never touched.
class Partitia::Tenanted::InstallGlobalMigrationsTaskTest < ActiveSupport::TestCase
  # Load the app's rake tasks once (they include lib/tasks/*.rake via the
  # engine), then re-enable the task before each test so it can run again —
  # rake tasks execute at most once per process by default.
  Rails.application.load_tasks unless Rake::Task.task_defined?("partitia:tenanted:install:global_migrations")

  # A tmp destination standing in for the host's db/global_migrate, and a tmp
  # source dir shaped like <engine_root>/db/global_migrate so the task's
  # scope-label derivation (parent.parent.basename) yields a clean label.
  setup do
    @task = Rake::Task["partitia:tenanted:install:global_migrations"]
    @tmp_root = Pathname.new(Dir.mktmpdir)
    @destination = @tmp_root.join("host/db/global_migrate")
    @source_dir = @tmp_root.join("acme_engine/db/global_migrate")

    @task.reenable

    FileUtils.mkdir_p(@source_dir)
    File.write(@source_dir.join("20260101000000_create_widgets.rb"), <<~RUBY)
      class CreateWidgets < ActiveRecord::Migration[8.1]
        def change
          create_table :widgets
        end
      end
    RUBY
  end

  teardown do
    FileUtils.remove_entry(@tmp_root) if @tmp_root.exist?
  end

  # Point the task at our fixtures: it reads the source list from the registry
  # and computes the destination from Rails.root + the :global search path
  # (migrations_paths_for.fetch(:global) -> "db/global_migrate", the real value;
  # the destination becomes tmp_root/host/db/global_migrate). Returns stdout.
  def invoke(global: [ @source_dir.to_s ])
    Partitia::Support.stub(:migrations_paths, { global: global }) do
      Rails.stub(:root, @tmp_root.join("host")) do
        capture_io { @task.invoke }.first
      end
    end
  end

  test "copies global migrations from the registry into the host db/global_migrate" do
    assert_match(/Copied 1 global migration/, invoke)

    copied = Dir.children(@destination)

    assert_equal 1, copied.size
    # Rails' Migration.copy suffixes the file with the scope (engine dir name).
    assert_match(/create_widgets\.acme_engine\.rb\z/, copied.first)
  end

  test "stamps the copied migration with its originating scope" do
    invoke

    body = File.read(@destination.join(Dir.children(@destination).first))

    assert_includes body, "This migration comes from acme_engine"
  end

  test "is idempotent — a second run copies nothing" do
    invoke
    @task.reenable

    assert_match(/already present/, invoke)
    assert_equal 1, Dir.children(@destination).size
  end

  test "no-ops without creating the destination when no global migrations are registered" do
    assert_match(/nothing to copy/, invoke(global: nil))
    assert_not @destination.exist?
  end
end
