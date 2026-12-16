require "test_helper"
require "rake"
require "partitia/tenanted/migration_status"

class Partitia::Tenanted::MigrateStatusTaskTest < ActiveSupport::TestCase
  Rails.application.load_tasks unless Rake::Task.task_defined?("partitia:tenanted:migrate:status")

  GLOBAL_VERSION = "20260601033001".freeze

  setup do
    @task = Rake::Task["partitia:tenanted:migrate:status"]
    @task.reenable
  end

  teardown { ENV.delete("ARTENANT") }

  def output_of_task
    capture_io { @task.invoke }.first
  end

  # Mark one applied tenant migration as pending, behind activerecord-tenanted's back.
  def unapply_first_migration(handle)
    path = Rails.root.join("storage/test/#{handle}.sqlite3").to_s
    db = SQLite3::Database.new(path)
    version = db.get_first_value("SELECT version FROM schema_migrations ORDER BY version")
    db.execute("DELETE FROM schema_migrations WHERE version = ?", [ version ])
    db.close
    version
  end

  test "prints the global, platform and each tenant database, in that order" do
    Partitia::Tenanted.provision_platform!(owner_email: "root@platform.test")
    tenant = create_tenant!(subdomain: "acme")

    output = output_of_task

    assert_match(
      /^global: storage\/test\.sqlite3$.*^platform \(reserved\): storage\/test\/platform\.sqlite3$.*^tenant #{tenant.handle} \(acme\): storage\/test\/#{tenant.handle}\.sqlite3$/m,
      output
    )
    assert_match(/^\s+up\s+#{GLOBAL_VERSION}\s+Create partitia tenanted tenants$/, output)
    assert_includes output, " Status   Migration ID    Migration Name"
    assert_match(/^3 databases; none pending$/, output)
  end

  test "reports pending tenant migrations as down without raising PendingMigrationError" do
    tenant = create_tenant!(subdomain: "acme")
    version = unapply_first_migration(tenant.handle)

    output = output_of_task

    assert_match(/^\s+down\s+#{version}\s/, output)
    assert_match(/pending: tenant #{tenant.handle} \(acme\) \(1\)$/, output)
  end

  test "limits the report to one database with ARTENANT" do
    tenant = create_tenant!(subdomain: "acme")
    create_tenant!(subdomain: "other")
    ENV["ARTENANT"] = tenant.handle

    output = output_of_task

    assert_includes output, "tenant #{tenant.handle} (acme)"
    assert_not_includes output, "global:"
    assert_not_includes output, "other"
    assert_match(/^1 database; none pending$/, output)
  end

  test "aborts on an unknown ARTENANT, listing the known databases" do
    ENV["ARTENANT"] = "nope"

    _, err = capture_io do
      assert_raises(SystemExit) { @task.invoke }
    end

    assert_match(/No database "nope". Known: global/, err)
  end
end

class Partitia::Tenanted::MigrationStatusTest < ActiveSupport::TestCase
  test "reports a database that doesn't exist yet as not created, without creating it" do
    config = Partitia::Tenanted::MigrationStatus.tenant_config("ghost")

    report = Partitia::Tenanted::MigrationStatus.report("tenant ghost", config)

    assert_nil report.rows
    assert_not File.exist?(Rails.root.join("storage/test/ghost.sqlite3"))
    assert_equal "1 database; none pending; not created: tenant ghost", Partitia::Tenanted::MigrationStatus.summary([ report ])
  end

  test "reports every migration pending on a database nothing has migrated yet" do
    path = Rails.root.join("storage/test/blank.sqlite3")
    path.dirname.mkpath
    SQLite3::Database.new(path.to_s).close

    report = Partitia::Tenanted::MigrationStatus.report("tenant blank", Partitia::Tenanted::MigrationStatus.tenant_config("blank"))

    assert_not_empty report.rows
    assert_equal [ "down" ], report.rows.map(&:first).uniq
  ensure
    FileUtils.rm_f(path)
  end
end
