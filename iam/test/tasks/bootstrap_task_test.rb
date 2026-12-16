require "test_helper"
require "rake"

class BootstrapTaskTest < ActiveSupport::TestCase
  setup { Rails.application.load_tasks unless Rake::Task.task_defined?("partitia:iam:bootstrap") }

  private def run_task
    task = Rake::Task["partitia:iam:bootstrap"]
    task.reenable
    stdout, stderr = capture_io { task.invoke }

    assert_match(/partitia:iam:bootstrap: root/, stderr)
    stdout
  end

  test "prints an unclaimed root's link token and login URL, then says claimed once root has a link" do
    out = run_task
    token = out[/^LINK_TOKEN=(\S+)$/, 1]

    assert out.start_with?("ROOT=unclaimed\n")
    assert_includes out, "LOGIN_URL=http://localhost:3000/auth/login?link_token=#{token}\n"
    root = Partitia::Iam::HumanPrincipal.find_by_link_token(token)

    assert_predicate root, :root?

    root.identity_links.create!(issuer: "https://idp", subject: "sub-1")

    assert_equal "ROOT=claimed\n", run_task
  end

  test "builds LOGIN_URL on URL when given (the address the browser uses)" do
    ENV["URL"] = "http://172.31.16.185:3601/"
    out = run_task
    token = out[/^LINK_TOKEN=(\S+)$/, 1]

    assert_includes out, "LOGIN_URL=http://172.31.16.185:3601/auth/login?link_token=#{token}\n"
  ensure
    ENV.delete("URL")
  end
end
