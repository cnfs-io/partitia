# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "fileutils"
require "active_record"
require "factory_bot"

# Seed sets (cnfs-wpkl) on ActiveRecord (an in-memory SQLite), without Rails: the schemas are
# given, as Seeds.schemas would read them from the engines' db/seed_schema.yml
class Partitia::Support::SeedsTest < ActiveSupport::TestCase
  Seeds = Partitia::Support::Seeds

  class Record < ActiveRecord::Base
    self.abstract_class = true
    establish_connection(adapter: "sqlite3", database: ":memory:")
  end

  ActiveRecord::Migration.verbose = false
  Record.connection.then do |db|
    db.create_table(:seed_people) { |t| t.string :name, null: false; t.string :email }
    db.create_table(:seed_links) { |t| t.references :person; t.string :issuer; t.string :subject }
    db.create_table(:seed_companies) { |t| t.string :name, null: false; t.string :website; t.integer :employees }
    db.create_table :seed_contacts do |t|
      t.string :name
      t.string :email
      t.references :company
      t.references :owner, polymorphic: true
      t.string :created_by
    end
    db.create_table(:seed_notes) { |t| t.references :subject, polymorphic: true; t.string :body }
  end

  class Person < Record
    self.table_name = "seed_people"
    has_many :identity_links, class_name: "Partitia::Support::SeedsTest::Link"
    validates :name, presence: true
  end

  class Link < Record
    self.table_name = "seed_links"
    belongs_to :person
  end

  class Company < Record
    self.table_name = "seed_companies"
    validates :name, presence: true
    has_many :contacts, class_name: "Partitia::Support::SeedsTest::Contact"
    # Callbacks run: seeds go through the model
    before_save { self.website = website&.downcase }
  end

  class Contact < Record
    self.table_name = "seed_contacts"
    belongs_to :company, optional: true
    belongs_to :owner, polymorphic: true, optional: true
    before_create { self.created_by = Partitia::Support::Current.actor&.name if defined?(Partitia::Support::Current) }
  end

  class Note < Record
    self.table_name = "seed_notes"
    belongs_to :subject, polymorphic: true
  end

  SCHEMAS = [
    Seeds::Schema.new({ "people" => { "model" => Person.name, "key" => "email" } }, owner: "Iam"),
    Seeds::Schema.new({
      "crm/companies" => { "model" => Company.name, "keys" => %w[website name] },
      "crm/contacts" => { "model" => Contact.name, "key" => "email" },
      "crm/notes" => { "model" => Note.name, "key" => %w[subject body] }
    }, owner: "Crm")
  ].freeze

  # Tenancy without partitia-tenanted: each tenant of seed.yml, by its subdomain
  class FakeTenancy
    attr_reader :seen

    def initialize = @seen = []

    def each(tenants)
      return yield(nil) if tenants.empty?

      tenants.each do |tenant|
        @seen << tenant["subdomain"]
        yield tenant["subdomain"]
      end
    end
  end

  setup do
    @dir = Dir.mktmpdir("seeds")
    [ Link, Note, Contact, Company, Person ].each(&:delete_all)
  end

  teardown { FileUtils.rm_rf(@dir) }

  def write(file, text)
    path = File.join(@dir, file)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
  end

  def seed_set(seed_yml = "format: 1\n")
    write("seed.yml", seed_yml)
    write("people.yml", <<~YAML)
      yann: { name: Yann, email: yann@example.com }
      sox: { name: Sox, email: sox@example.com }
    YAML
    write("crm/companies.yml", <<~YAML)
      harbourview: { name: Harbourview Logistics, website: Harbourview.example }
      acme: { name: Acme }
    YAML
    write("crm/contacts.yml", <<~YAML)
      bob: { name: Bob, email: bob@harbourview.example, company: harbourview, owner: yann, _actor: sox }
      eve: { name: Eve, email: eve@example.com, owner: sox }
    YAML
    write("crm/notes.yml", <<~YAML)
      called: { subject: bob, body: "Called on <%= Date.new(2026, 12, 1) %>" }
      visit: { subject: acme (Partitia::Support::SeedsTest::Company), body: Visited }
    YAML
  end

  def load_set(**options) = Seeds.load(@dir, schemas: SCHEMAS, tenancy: FakeTenancy.new, env: "test", **options)

  test "loads every file through its model, labels resolved across files" do
    seed_set
    result = load_set

    bob = Contact.find_by!(email: "bob@harbourview.example")

    assert_equal "Harbourview Logistics", bob.company.name
    assert_equal "Yann", bob.owner.name
    assert_equal "harbourview.example", bob.company.website # the callback ran
    assert_equal bob, Note.find_by!(body: "Called on 2026-12-01").subject
    assert_equal "Acme", Note.find_by!(body: "Visited").subject.name
    assert_equal({ created: 2, updated: 0, unchanged: 0 }, result.tenants[nil]["crm/contacts"])
  end

  test "is idempotent: a second load finds every record by its natural key" do
    seed_set
    load_set
    result = load_set

    assert_equal 2, Person.count
    assert_equal 2, Company.count
    assert_equal 2, Contact.count
    assert_equal 2, Note.count
    assert_equal({ created: 0, updated: 0, unchanged: 2 }, result.tenants[nil]["crm/notes"])
  end

  test "updates a record whose attributes changed" do
    seed_set
    load_set
    write("crm/companies.yml", "harbourview: { name: Harbourview Logistics, website: harbourview.example, employees: 40 }\nacme: { name: Acme }\n")
    result = load_set

    assert_equal 40, Company.find_by!(name: "Harbourview Logistics").employees
    assert_equal({ created: 0, updated: 1, unchanged: 1 }, result.tenants[nil]["crm/companies"])
  end

  test "a natural key's alternatives: the first the row has" do
    seed_set
    load_set
    Company.find_by!(name: "Acme").update!(website: nil)
    write("crm/companies.yml", "harbourview: { name: Harbourview Logistics, website: harbourview.example }\nacme: { name: Acme, employees: 3 }\n")
    load_set

    assert_equal 1, Company.where(name: "Acme").count
    assert_equal 3, Company.find_by!(name: "Acme").employees
  end

  test "saves a row as its _actor" do
    seed_set
    load_set

    assert_equal "Sox", Contact.find_by!(email: "bob@harbourview.example").created_by
    assert_nil Contact.find_by!(email: "eve@example.com").created_by
  end

  test "loads per tenant, each with its own labels" do
    seed_set("format: 1\ntenants:\n  - { name: Acme, subdomain: acme, owner_email: o@acme.example }\n  - { name: Beta, subdomain: beta, owner_email: o@beta.example }\n")
    tenancy = FakeTenancy.new
    result = Seeds.load(@dir, schemas: SCHEMAS, tenancy: tenancy, env: "test")

    assert_equal %w[acme beta], tenancy.seen
    assert_equal %w[acme beta], result.tenants.keys
  end

  test "tenants without partitia-tenanted raise" do
    seed_set("format: 1\ntenants: [{ name: Acme, subdomain: acme, owner_email: o@acme.example }]\n")

    error = assert_raises(Seeds::Error) { Seeds.load(@dir, schemas: SCHEMAS, tenancy: Seeds::Tenancy::None.new, env: "test") }
    assert_match(/not tenanted/, error.message)
  end

  test "raises on a file no schema reads" do
    seed_set
    write("crm/deals.yml", "big: { name: Big }\n")

    error = assert_raises(Seeds::UnknownFile) { load_set }
    assert_match(%r{crm/deals.yml}, error.message)
    assert_equal 0, Person.count # checked before anything loads
  end

  test "raises on an unknown label" do
    seed_set
    write("crm/contacts.yml", "bob: { name: Bob, email: bob@example.com, company: nowhere }\n")

    error = assert_raises(Seeds::UnknownLabel) { load_set }
    assert_match(/crm\/contacts.yml bob: no record labelled nowhere/, error.message)
  end

  test "raises on an ambiguous polymorphic label" do
    seed_set
    write("crm/companies.yml", "yann: { name: Yann's }\n")
    write("crm/notes.yml", "n: { subject: yann, body: Hi }\n")

    assert_raises(Seeds::UnknownLabel) { load_set }
  end

  test "raises on a row without its natural key, and on an unknown attribute" do
    seed_set
    write("crm/contacts.yml", "bob: { name: Bob }\n")
    assert_raises(Seeds::UnknownKey) { load_set }

    write("crm/contacts.yml", "bob: { name: Bob, email: bob@example.com, shoe_size: 44 }\n")
    error = assert_raises(Seeds::UnknownKey) { load_set }
    assert_match(/shoe_size/, error.message)
  end

  test "an invalid record raises with where it is" do
    seed_set
    write("people.yml", "nobody: { email: nobody@example.com }\n")

    error = assert_raises(Seeds::Error) { load_set }
    assert_match(/people.yml nobody: Validation failed/, error.message)
  end

  test "seed.yml carries the format" do
    seed_set("format: 2\n")
    assert_raises(Seeds::FormatError) { load_set }

    FileUtils.rm(File.join(@dir, "seed.yml"))
    assert_raises(Seeds::Error) { load_set }
  end

  test "a file in two schemas raises" do
    seed_set
    twice = SCHEMAS + [ Seeds::Schema.new({ "people" => { "model" => Person.name, "key" => "name" } }, owner: "Host") ]

    assert_raises(Seeds::FormatError) { Seeds.load(@dir, schemas: twice, tenancy: FakeTenancy.new, env: "test") }
  end

  test "identity_by_email links each person by email and reports who signs in" do
    seed_set("format: 1\nsign_in: { method: identity_by_email, issuer: http://idp.example/ }\n")
    result = load_set
    load_set

    assert_equal [ %w[yann yann@example.com], %w[sox sox@example.com] ], result.sign_in
    assert_equal 2, Link.count
    assert_equal "yann@example.com", Person.find_by!(name: "Yann").identity_links.sole.subject
  end

  test "identity_by_email is refused in production" do
    seed_set("format: 1\nsign_in: { method: identity_by_email, issuer: http://idp.example/ }\n")

    assert_raises(Seeds::SignInRefused) { load_set(env: "production") }
    assert_equal 0, Person.count
  end

  test "an unknown sign_in method raises" do
    seed_set("format: 1\nsign_in: magic_link\n")

    assert_raises(Seeds::FormatError) { load_set }
  end

  test "factories.rb runs on FactoryBot, with the set's labels; top_up stays idempotent" do
    seed_set
    FactoryBot.define do
      factory :seeds_test_contact, class: "Partitia::Support::SeedsTest::Contact" do
        sequence(:name) { |n| "Prospect #{n}" }
      end
    end
    write("factories.rb", "top_up :seeds_test_contact, 3, owner: label(:yann)\n")

    Partitia::Support.stub(:factory_paths, []) do
      load_set
      load_set
    end

    # Up to 3 contacts Yann owns: Bob, and two made
    assert_equal 3, Contact.where(owner: Person.find_by!(name: "Yann")).count
    assert_equal 2, Contact.where("name LIKE 'Prospect%'").count
  ensure
    FactoryBot.factories.clear
  end

  test "schemas: format and keys" do
    file = File.join(@dir, "seed_schema.yml")
    File.write(file, "format: 1\nfiles:\n  crm/deals: { model: Deal, key: [name, contact] }\n  crm/companies: { model: Company, keys: [website, name] }\n")
    schema = Seeds::Schema.read(file, owner: "Crm")

    assert_equal [ [ %w[name contact] ], [ %w[website], %w[name] ] ], schema.entries.map(&:keys)
    File.write(file, "files: {}\n")
    assert_raises(Seeds::FormatError) { Seeds::Schema.read(file, owner: "Crm") }
    assert_raises(Seeds::FormatError) { Seeds::Schema.new({ "x" => { "model" => "X" } }, owner: "Crm") }
  end

  test "engines in catalog dependency order: after the engines their gems depend on or install after" do
    engine = ->(name) { Class.new { define_singleton_method(:name) { name } } }
    tenanted, iam, crm, chat = engine.("Partitia::Tenanted::Engine"), engine.("Partitia::Iam::Engine"), engine.("Appwork::Crm::Engine"), engine.("Appwork::Chatter::Engine")
    spec = lambda do |name, deps, after = nil|
      Gem::Specification.new do |s|
        s.name = name
        s.version = "0"
        deps.each { |dep| s.add_dependency(dep) }
        s.metadata["partitia.install_after"] = after if after
      end
    end
    specs = {
      tenanted => spec.("partitia-tenanted", [], "partitia-iam"),
      iam => spec.("partitia-iam", %w[partitia-support]),
      crm => spec.("appwork-crm", %w[partitia-ui]),
      chat => spec.("appwork-chatter", [], "appwork-crm partitia-tenanted")
    }

    Seeds.stub(:gem_spec, ->(e) { specs[e] }) do
      assert_equal [ crm, iam, tenanted, chat ], Seeds.engines_in_dependency_order([ tenanted, iam, crm, chat ])
    end
  end
end
