require "test_helper"
require "active_record"
require "active_job"

# Extensions in process, on ActiveRecord without Rails: each test builds its own model and
# module (names unique per test: load hooks are global and permanent). Boot, reload and
# production are tested on a real app in extensions_app_test.rb.
class Partitia::Support::ExtensionsTest < ActiveSupport::TestCase
  def self.define_schema
    @define_schema ||= begin
      ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
      ActiveRecord::Schema.verbose = false
      ActiveRecord::Schema.define do
        create_table(:ext_contacts) { |t| t.string :email }
        create_table(:ext_notes) { |t| t.integer :contact_id }
      end
      true
    end
  end

  setup do
    self.class.define_schema
    @ns = "ExtTest#{SecureRandom.hex(4)}"
    @space = Object.const_set(@ns, Module.new)
  end

  teardown { Partitia::Support::Extensions.reset! }

  # An engine model: ExtTestXXXX::Contact with a has_many, a scope and a method, then the point
  def define_engine_model(point: true)
    mod = @space
    mod.const_set(:Note, Class.new(ActiveRecord::Base) { self.table_name = "ext_notes" })
    klass = Class.new(ActiveRecord::Base) do
      self.table_name = "ext_contacts"
    end
    mod.const_set(:Contact, klass)
    klass.class_eval do
      has_many :notes, class_name: "#{mod.name}::Note", foreign_key: :contact_id
      scope :recent, -> { order(id: :desc) }
      def label = email
    end
    klass.extension_point if point
    klass
  end

  def define_extension(name = "Extension", &body)
    @space.const_set(name, Module.new { extend ActiveSupport::Concern; module_eval(&body) })
    "#{@ns}::#{name}"
  end

  test "names a model's point by its full name" do
    assert_equal :appwork_crm_contact, Partitia::Support::Extensions.point_name("Appwork::Crm::Contact")
  end

  test "includes a registered module when the model reaches its extension_point" do
    extension = define_extension do
      included { scope :with_email, -> { where.not(email: nil) } }
      def shout = email.upcase
    end
    Partitia::Support.extend_model "#{@ns}::Contact", with: extension
    klass = define_engine_model

    assert_includes klass.ancestors, extension.constantize
    assert_equal "A@B.C", klass.new(email: "a@b.c").shout
    assert_respond_to klass, :with_email
  end

  test "includes it at once when the model already loaded (registration order doesn't matter)" do
    klass = define_engine_model
    extension = define_extension { def shout = "hi" }
    Partitia::Support.extend_model klass.name, with: extension

    assert_equal "hi", klass.new.shout
  end

  test "lets an extension add associations, validations, callbacks and scopes" do
    klass = define_engine_model
    extension = define_extension do
      included do
        has_many :more_notes, class_name: "Object", foreign_key: :contact_id, dependent: :restrict_with_error
        validates :email, length: { maximum: 50 }
        before_save { self.email = email&.strip }
        after_create_commit { nil }
        normalizes :email, with: ->(email) { email.downcase }
        scope :mine, -> { all }
      end
    end

    Partitia::Support.extend_model klass.name, with: extension

    assert_predicate klass.reflect_on_association(:more_notes), :present?
  end

  {
    "a method" => [ proc { def label = "x" }, /#label/ ],
    "a scope" => [ proc { included { scope :recent, -> { all } } }, /\.recent/ ],
    "an association" => [ proc { included { has_many :notes, class_name: "Object" } }, /association notes/ ],
    "a framework method" => [ proc { def save(*) = true }, /#save/ ],
    "a class method" => [ proc { class_methods { def find_by_sql(*) = [] } }, /\.find_by_sql/ ]
  }.each do |what, (body, message)|
    test "refuses a module that would replace #{what}" do
      klass = define_engine_model
      extension = define_extension(&body)

      error = assert_raises(Partitia::Support::Extensions::Conflict) do
        Partitia::Support.extend_model klass.name, with: extension
      end
      assert_match message, error.message
    end
  end

  test ".verify! passes when every registration resolved and applied" do
    klass = define_engine_model
    Partitia::Support.extend_model klass.name, with: define_extension { def shout = 1 }

    assert_same true, Partitia::Support::Extensions.verify!
  end

  test ".verify! raises on an unknown model" do
    Partitia::Support.extend_model "#{@ns}::Nope", with: define_extension { def shout = 1 }

    assert_verify_error(/unknown model #{@ns}::Nope/)
  end

  test ".verify! raises on an unknown module" do
    Partitia::Support.extend_model "#{@ns}::Contact", with: "#{@ns}::Missing" # before the model loads, as at boot

    assert_verify_error(/unknown module #{@ns}::Missing/)
  end

  test ".verify! raises on a model without an extension_point" do
    klass = define_engine_model(point: false)
    Partitia::Support.extend_model klass.name, with: define_extension { def shout = 1 }

    assert_verify_error(/not an extension point/)
  end

  test ".verify! raises on an unknown on_event job" do
    Partitia::Support.on_event "ext.thing.happened", job: "NoSuchJob"

    assert_verify_error(/unknown job NoSuchJob/)
  end

  test "takes names, not classes" do
    error = assert_raises(ArgumentError) { Partitia::Support.extend_model Object, with: "X" }
    assert_match(/give a name/, error.message)
  end

  test "refuses registrations after boot" do
    Partitia::Support::Extensions.freeze!

    error = assert_raises(Partitia::Support::Extensions::Error) { Partitia::Support.extend_model "A::B", with: "C" }
    assert_match(/after boot/, error.message)
  end

  private

  def assert_verify_error(message)
    error = assert_raises(Partitia::Support::Extensions::Error) { Partitia::Support::Extensions.verify! }
    assert_match message, error.message
  end
end

class Partitia::Support::EventJobsTest < ActiveSupport::TestCase
  setup do
    @job_class = Class.new(ActiveJob::Base) do
      def self.name = "ExtTestJob"
      def self.enqueued = (@enqueued ||= [])

      # Where a tenant-carrying job captures the tenant: when it is built
      def initialize(*)
        super
        @built_with = Thread.current[:ext_test_tenant]
      end

      def enqueue(*) = self.class.enqueued << [ arguments, @built_with ]
    end
    stub_const("ExtTestJob", @job_class)
  end

  teardown { Partitia::Support::Extensions.reset! }

  test "enqueues the named job with the payload and the event's context, in the reporter's context" do
    Partitia::Support.on_event "crm.deal.won", job: "ExtTestJob"

    begin
      Thread.current[:ext_test_tenant] = "acme"
      ActiveSupport.event_reporter.set_context(request_id: "r1")
      ActiveSupport.event_reporter.notify("crm.deal.won", id: 7, amount: "10.0")
    ensure
      Thread.current[:ext_test_tenant] = nil
      ActiveSupport.event_reporter.clear_context
    end

    assert_equal [ [ [ { id: 7, amount: "10.0", event_context: { request_id: "r1" } } ], "acme" ] ], @job_class.enqueued
  end

  test "refuses a name off the <engine>.<record>.<verb> convention" do
    error = assert_raises(ArgumentError) { Partitia::Support.on_event "appwork_crm.deal", job: "ExtTestJob" }

    assert_match(/<engine>.<record>.<verb>/, error.message)
  end

  test "leaves other events alone" do
    Partitia::Support.on_event "crm.deal.won", job: "ExtTestJob"

    ActiveSupport.event_reporter.notify("crm.deal.lost", id: 7)

    assert_empty @job_class.enqueued
  end
end
