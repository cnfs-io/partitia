require "test_helper"

class Partitia::Support::InstrumentableTest < ActiveSupport::TestCase
  # A stand-in for a namespaced CNFS model. stub_const gives it a real,
  # fully-qualified name so component_tag / demodulize behave as in production.
  setup do
    stub_const("Partitia::Okf::Bundle", Class.new do
      include Partitia::Support::Instrumentable

      def do_create(&block)
        instrument(:create, bundle_id: 7, path: "/tmp/x", &block)
      end
    end)
  end

  test ".event_name composes <component>.<class>.<verb> from a fully-qualified name" do
    assert_equal "partitia_okf.bundle.create", Partitia::Support::Instrumentable.event_name("Partitia::Okf::Bundle", :create)
  end

  test ".event_name accepts a string verb identically" do
    assert_equal "partitia_okf.bundle.create", Partitia::Support::Instrumentable.event_name("Partitia::Okf::Bundle", "create")
  end

  test ".event_name tags a registered family's engine by family and engine" do
    namespaces = Partitia::Support.component_namespaces
    Partitia::Support.stub(:component_namespaces, namespaces | [ "Appwork" ]) do
      assert_equal "appwork_crm.deal.won", Partitia::Support::Instrumentable.event_name("Appwork::Crm::Deal", :won)
      assert_equal "partitia_iam", Partitia::Support.component_tag("Partitia::Iam::User")
      assert_equal "partitia_okf", Partitia::Support.component_tag("Okf::Button")
    end
  end

  test ".event_name tags an unregistered namespace by its first segment, partitia-prefixed" do
    assert_equal "partitia_appwork.deal.won", Partitia::Support::Instrumentable.event_name("Appwork::Crm::Deal", :won)
  end

  test ".event_name reuses component_tag for the component half, so it matches the log tag" do
    component = Partitia::Support::Instrumentable.event_name("Partitia::Okf::Bundle", :x).split(".").first

    assert_equal Partitia::Support.component_tag("Partitia::Okf::Bundle"), component
  end

  test "#instrument emits an ActiveSupport::Notifications event named for the instance's class" do
    events = capture_events("partitia_okf.bundle.create") do
      Partitia::Okf::Bundle.new.do_create { :done }
    end

    assert_equal 1, events.size
  end

  test "#instrument passes the payload through and yields it for enrichment" do
    events = capture_events("partitia_okf.bundle.create") do
      Partitia::Okf::Bundle.new.do_create { |pl| pl[:concept_count] = 3 }
    end
    payload = events.first.last

    assert_equal 7, payload[:bundle_id]
    assert_equal "/tmp/x", payload[:path]
    assert_equal 3, payload[:concept_count]
  end

  test "#instrument returns the block's value" do
    assert_equal :the_return, Partitia::Okf::Bundle.new.do_create { :the_return }
  end

  test ".instrument (class-level) uses the class's own name as the subject" do
    events = capture_events("partitia_okf.bundle.build") do
      Partitia::Okf::Bundle.instrument(:build) { :ok }
    end

    assert_equal 1, events.size
  end

  private

  # Collect notifications matching an exact event name emitted during the block.
  def capture_events(name)
    seen = []
    sub = ActiveSupport::Notifications.subscribe(name) { |*args| seen << args }
    yield
    seen
  ensure
    ActiveSupport::Notifications.unsubscribe(sub)
  end
end
