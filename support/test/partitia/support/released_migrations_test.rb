require "test_helper"
require "tmpdir"
require "fileutils"
require "open3"
require "stringio"
require "partitia/support/released_migrations"

class Partitia::Support::ReleasedMigrationsTest < ActiveSupport::TestCase
  setup do
    @repo = Dir.mktmpdir("released-migrations")
    git "init", "-q", "-b", "main"
    write "iam/db/migrate/20260101000000_create_things.rb", "create_table :things\n"
    write "tenanted/db/global_migrate/20260101000001_create_tenants.rb", "create_table :tenants\n"
    write "iam/lib/iam.rb", "module Iam; end\n"
    commit "first"
  end

  teardown { FileUtils.rm_rf(@repo) }

  test "compares with main before there is a tag, then with the last tag" do
    assert_equal "main", Partitia::Support::ReleasedMigrations.base(@repo)

    git "tag", "v0.1.0"

    assert_equal "v0.1.0", Partitia::Support::ReleasedMigrations.base(@repo)
  end

  test "passes new migrations and other changes" do
    git "tag", "v0.1.0"
    write "iam/db/migrate/20260201000000_add_name.rb", "add_column :things, :name, :string\n"
    write "iam/lib/iam.rb", "module Iam; VERSION = 1; end\n"

    assert_empty Partitia::Support::ReleasedMigrations.changes(@repo)
    assert_equal 0, check
  end

  test "fails on an edited or deleted released migration" do
    git "tag", "v0.1.0"
    write "iam/db/migrate/20260101000000_create_things.rb", "create_table :things, id: :uuid\n"
    FileUtils.rm(File.join(@repo, "tenanted/db/global_migrate/20260101000001_create_tenants.rb"))
    commit "edit"

    out = StringIO.new

    assert_equal 1, check(out)
    assert_includes out.string, "changed: iam/db/migrate/20260101000000_create_things.rb"
    assert_includes out.string, "deleted: tenanted/db/global_migrate/20260101000001_create_tenants.rb"
    assert_includes out.string, "since v0.1.0"
  end

  test "a whole gem removed, and a test app's migrations, are not changes" do
    write "crm/test/dummy/db/migrate/20260101000002_create_people.rb", "create_table :people\n"
    commit "dummy"
    git "tag", "v0.1.0"
    FileUtils.rm_rf(File.join(@repo, "tenanted"))
    write "crm/test/dummy/db/migrate/20260101000002_create_people.rb", "create_table :humans\n"

    assert_equal 0, check
  end

  test "a migration added after the tag may still change" do
    git "tag", "v0.1.0"
    write "iam/db/migrate/20260201000000_add_name.rb", "add_column :things, :name, :string\n"
    commit "new"
    write "iam/db/migrate/20260201000000_add_name.rb", "add_column :things, :name, :text\n"

    assert_equal 0, check
  end

  private

  def check(out = StringIO.new) = Partitia::Support::ReleasedMigrations.check(@repo, out: out)

  def write(path, content)
    FileUtils.mkdir_p(File.dirname(File.join(@repo, path)))
    File.write(File.join(@repo, path), content)
  end

  def commit(message)
    git "add", "-A"
    git "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", message
  end

  def git(*args)
    out, status = Open3.capture2e("git", "-C", @repo, *args)
    raise out unless status.success?

    out
  end
end
