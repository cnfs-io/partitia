require "active_record"
require "active_job"

# Extensions in process, on ActiveRecord without Rails: each example builds its own model and
# module (names unique per example: load hooks are global and permanent). Boot, reload and
# production are spec'd on a real app in extensions_app_spec.rb.
RSpec.describe Partitia::Support::Extensions do
  before(:all) do
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
    ActiveRecord::Schema.verbose = false
    ActiveRecord::Schema.define do
      create_table(:ext_contacts) { |t| t.string :email }
      create_table(:ext_notes) { |t| t.integer :contact_id }
    end
  end

  after { described_class.reset! }

  let(:ns) { "ExtSpec#{SecureRandom.hex(4)}" }
  let(:space) { Object.const_set(ns, Module.new) }

  # An engine model: ExtSpecXXXX::Contact with a has_many, a scope and a method, then the point
  def define_engine_model(point: true)
    mod = space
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
    space.const_set(name, Module.new { extend ActiveSupport::Concern; module_eval(&body) })
    "#{ns}::#{name}"
  end

  it "names a model's point by its full name" do
    expect(described_class.point_name("Appwork::Crm::Contact")).to eq(:appwork_crm_contact)
  end

  it "includes a registered module when the model reaches its extension_point" do
    extension = define_extension do
      included { scope :with_email, -> { where.not(email: nil) } }
      def shout = email.upcase
    end
    Partitia::Support.extend_model "#{ns}::Contact", with: extension
    klass = define_engine_model

    expect(klass.include?(extension.constantize)).to be(true)
    expect(klass.new(email: "a@b.c").shout).to eq("A@B.C")
    expect(klass).to respond_to(:with_email)
  end

  it "includes it at once when the model already loaded (registration order doesn't matter)" do
    klass = define_engine_model
    extension = define_extension { def shout = "hi" }
    Partitia::Support.extend_model klass.name, with: extension

    expect(klass.new.shout).to eq("hi")
  end

  it "lets an extension add associations, validations, callbacks and scopes" do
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

    expect { Partitia::Support.extend_model klass.name, with: extension }.not_to raise_error
    expect(klass.reflect_on_association(:more_notes)).to be_present
  end

  describe "refusing a module that would replace" do
    let!(:klass) { define_engine_model }

    {
      "a method" => [ proc { def label = "x" }, /#label/ ],
      "a scope" => [ proc { included { scope :recent, -> { all } } }, /\.recent/ ],
      "an association" => [ proc { included { has_many :notes, class_name: "Object" } }, /association notes/ ],
      "a framework method" => [ proc { def save(*) = true }, /#save/ ],
      "a class method" => [ proc { class_methods { def find_by_sql(*) = [] } }, /\.find_by_sql/ ]
    }.each do |what, (body, message)|
      it "refuses #{what}" do
        extension = define_extension(&body)

        expect { Partitia::Support.extend_model klass.name, with: extension }
          .to raise_error(described_class::Conflict, message)
      end
    end
  end

  describe ".verify!" do
    it "passes when every registration resolved and applied" do
      klass = define_engine_model
      Partitia::Support.extend_model klass.name, with: define_extension { def shout = 1 }

      expect(described_class.verify!).to be(true)
    end

    it "raises on an unknown model" do
      Partitia::Support.extend_model "#{ns}::Nope", with: define_extension { def shout = 1 }

      expect { described_class.verify! }.to raise_error(described_class::Error, /unknown model #{ns}::Nope/)
    end

    it "raises on an unknown module" do
      Partitia::Support.extend_model "#{ns}::Contact", with: "#{ns}::Missing" # before the model loads, as at boot

      expect { described_class.verify! }.to raise_error(described_class::Error, /unknown module #{ns}::Missing/)
    end

    it "raises on a model without an extension_point" do
      klass = define_engine_model(point: false)
      Partitia::Support.extend_model klass.name, with: define_extension { def shout = 1 }

      expect { described_class.verify! }.to raise_error(described_class::Error, /not an extension point/)
    end

    it "raises on an unknown on_event job" do
      Partitia::Support.on_event "ext.thing.happened", job: "NoSuchJob"

      expect { described_class.verify! }.to raise_error(described_class::Error, /unknown job NoSuchJob/)
    end
  end

  it "takes names, not classes" do
    expect { Partitia::Support.extend_model Object, with: "X" }.to raise_error(ArgumentError, /give a name/)
  end

  it "refuses registrations after boot" do
    described_class.freeze!

    expect { Partitia::Support.extend_model "A::B", with: "C" }.to raise_error(described_class::Error, /after boot/)
  end
end

RSpec.describe Partitia::Support::EventJobs do
  after { Partitia::Support::Extensions.reset! }

  let(:job_class) do
    Class.new(ActiveJob::Base) do
      def self.name = "ExtSpecJob"
      def self.enqueued = (@enqueued ||= [])

      # Where a tenant-carrying job captures the tenant: when it is built
      def initialize(*)
        super
        @built_with = Thread.current[:ext_spec_tenant]
      end

      def enqueue(*) = self.class.enqueued << [ arguments, @built_with ]
    end
  end

  before { stub_const("ExtSpecJob", job_class) }

  it "enqueues the named job with the payload and the event's context, in the reporter's context" do
    Partitia::Support.on_event "crm.deal.won", job: "ExtSpecJob"

    Thread.current[:ext_spec_tenant] = "acme"
    ActiveSupport.event_reporter.set_context(request_id: "r1")
    ActiveSupport.event_reporter.notify("crm.deal.won", id: 7, amount: "10.0")
  ensure
    Thread.current[:ext_spec_tenant] = nil
    ActiveSupport.event_reporter.clear_context
    expect(job_class.enqueued).to eq([ [ [ { id: 7, amount: "10.0", event_context: { request_id: "r1" } } ], "acme" ] ])
  end

  it "leaves other events alone" do
    Partitia::Support.on_event "crm.deal.won", job: "ExtSpecJob"

    ActiveSupport.event_reporter.notify("crm.deal.lost", id: 7)

    expect(job_class.enqueued).to be_empty
  end
end
