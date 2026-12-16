require "erb"
require "yaml"
require "date"
require "pathname"
require "tsort"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/inflections"

module Partitia
  module Support
    # Seed sets (cnfs-wpkl): test data a client app provides in one format, loaded through the
    # models (validations and callbacks run, tenant provisioning included), so not fixtures.
    #
    #   db/seeds/default/
    #     seed.yml            format, name, tenants, sign_in
    #     people.yml          files at the set's root load first
    #     crm/contacts.yml    label => attributes, label references, ERB
    #     factories.rb        optional: bulk data through the engines' published factories
    #
    # Each engine declares the files it reads in its seed schema (paths["db/seed_schema.yml"],
    # db/seed_schema.yml): the model and the natural key a record is upserted by. The host app
    # declares its own the same way (its db/seed_schema.yml). No registry: the schemas are found
    # through the engine contract (Partitia::Support::Engine).
    #
    #   Partitia::Support::Seeds.load("db/seeds/default")
    module Seeds
      FORMAT = 1

      # The set's own files: everything else is a model file some schema declares, or an error
      SET_FILE = "seed.yml".freeze
      FACTORIES_FILE = "factories.rb".freeze

      SIGN_IN_METHODS = %w[none identity_by_email].freeze
      # identity_by_email links an IdP identity to a person by their email: never in production
      SIGN_IN_ENVS = %w[development test].freeze

      class Error < StandardError; end
      # A file in the set no schema declares, or a schema naming a model that isn't there
      class UnknownFile < Error; end
      # A label reference to a record the set doesn't define (or defines twice)
      class UnknownLabel < Error; end
      # A row without its model's natural key, or an attribute the model doesn't have
      class UnknownKey < Error; end
      # seed.yml or a schema that isn't in the format
      class FormatError < Error; end
      # identity_by_email outside development and test
      class SignInRefused < Error; end

      class << self
        # Load the seed set at `path` (a directory) into the app: per tenant (seed.yml's
        # tenants, provisioned when missing), else into the current database. Returns a Result.
        def load(path, **options) = Loader.new(path, **options).load

        # The seed schemas in load order: every engine in catalog dependency order (an engine
        # after the engines its gem depends on or installs after), then the host app.
        def schemas
          owners = engines_in_dependency_order
          owners += [ ::Rails ] if defined?(::Rails.root) && ::Rails.root
          owners.flat_map do |owner|
            Partitia::Support.existent_paths(owner, "db/seed_schema.yml").map { |file| Schema.read(file, owner: owner_name(owner)) }
          end
        end

        # Partitia::Support.engines, each after the engines its gem depends on (runtime
        # dependencies and partitia.install_after, the catalog's order); otherwise by name.
        def engines_in_dependency_order(engines = Partitia::Support.engines)
          gems = engines.to_h { |engine| [ engine, gem_spec(engine) ] }
          by_gem = gems.filter_map { |engine, spec| [ spec.name, engine ] if spec }.to_h
          needs = gems.to_h do |engine, spec|
            names = spec ? spec.runtime_dependencies.map(&:name) + spec.metadata["partitia.install_after"].to_s.split : []
            [ engine, names.filter_map { |name| by_gem[name] }.reject { |other| other.equal?(engine) }.sort_by(&:name) ]
          end
          each_node = ->(&block) { engines.sort_by(&:name).each(&block) }
          each_child = ->(engine, &block) { needs.fetch(engine, []).each(&block) }
          TSort.tsort(each_node, each_child)
        end

        # The loaded gem whose directory is the engine's root
        def gem_spec(engine)
          root = realpath(engine.root.to_s)
          Gem.loaded_specs.each_value.find { |spec| realpath(spec.full_gem_path) == root }
        end

        private

        def owner_name(owner) = defined?(::Rails) && owner.equal?(::Rails) ? "the host app" : owner.name

        def realpath(path)
          File.realpath(path)
        rescue SystemCallError
          File.expand_path(path)
        end
      end

      # YAML with ERB, as fixtures read it
      def self.read_yaml(file)
        text = ERB.new(File.read(file), trim_mode: "-").result(TOPLEVEL_BINDING.dup)
        YAML.safe_load(text, permitted_classes: [ Date, Time, Symbol ], aliases: true) || {}
      rescue Psych::Exception => e
        raise FormatError, "#{file}: #{e.message}"
      end

      # One engine's (or the host's) db/seed_schema.yml: the seed-set files it reads, in load
      # order, each with its model and natural key.
      #
      #   format: 1
      #   files:
      #     crm/stages:    { model: Appwork::Crm::Stage, key: name }
      #     crm/deals:     { model: Appwork::Crm::Deal, key: [name, contact] }  # both
      #     crm/companies: { model: Appwork::Crm::Company, keys: [website, name] } # the first the row has
      class Schema
        Entry = Struct.new(:file, :model_name, :keys, :owner, keyword_init: true) do
          def model
            model_name.constantize
          rescue NameError
            raise UnknownFile, "#{owner}'s seed schema: #{file} is #{model_name}, which isn't loaded"
          end

          def root? = !file.include?("/")
        end

        attr_reader :owner, :entries

        def self.read(file, owner:)
          data = Seeds.read_yaml(file)
          unless data.is_a?(Hash) && data["format"] == FORMAT && data["files"].is_a?(Hash)
            raise FormatError, "#{file}: a seed schema is format: #{FORMAT} and files: (file => model and key)"
          end

          new(data["files"], owner: owner, source: file)
        end

        def initialize(files, owner:, source: owner)
          @owner = owner
          @entries = files.map do |file, spec|
            spec = { "model" => spec } if spec.is_a?(String)
            model = spec["model"] or raise FormatError, "#{source}: #{file} names no model"
            keys = spec.key?("keys") ? Array(spec["keys"]) : [ spec["key"] ].compact
            raise FormatError, "#{source}: #{file} declares no natural key (key: or keys:)" if keys.empty?

            Entry.new(file: file.to_s.delete_suffix(".yml"), model_name: model, keys: keys.map { |key| Array(key).map(&:to_s) }, owner: owner)
          end
        end
      end

      # What a load did: per tenant (nil: the current database), each file's created, updated
      # and unchanged counts, and the people who sign in (label, email).
      class Result
        attr_reader :tenants, :sign_in

        def initialize
          @tenants = {}
          @sign_in = []
        end

        def count(tenant, file, outcome)
          files = @tenants[tenant] ||= {}
          counts = files[file] ||= { created: 0, updated: 0, unchanged: 0 }
          counts[outcome] += 1
        end

        def lines
          @tenants.flat_map do |tenant, files|
            files.map do |file, counts|
              "#{tenant ? "#{tenant}: " : ''}#{file}: #{counts.map { |outcome, n| "#{n} #{outcome}" }.join(', ')}"
            end
          end
        end
      end

      # The label map of one load (one tenant): label => the records the set gave that label,
      # across engines; a model's labels are unique.
      class Labels
        def initialize
          @records = Hash.new { |hash, label| hash[label] = [] }
        end

        def add(label, record, where:)
          base = record.class.base_class
          if @records[label].any? { |other| other.class.base_class == base && !other.equal?(record) }
            raise UnknownLabel, "#{where}: label #{label} is already a #{base.name}"
          end

          @records[label] << record unless @records[label].any? { |other| other.equal?(record) }
        end

        # The record labelled `reference` that is a `klass` (any class when nil). A polymorphic
        # reference may name its class, as fixtures do: "alice (Appwork::Crm::Contact)".
        def fetch(reference, klass, where:)
          label, class_name = reference.to_s.match(/\A\s*(\S+?)\s*(?:\((.+)\))?\s*\z/)&.captures
          klass = class_name.constantize if class_name
          found = @records.fetch(label, []).select { |record| klass.nil? || record.is_a?(klass) }
          raise UnknownLabel, "#{where}: no record labelled #{label}#{" (#{klass.name})" if klass}" if found.empty?
          if found.size > 1
            raise UnknownLabel, "#{where}: #{label} is a #{found.map { |r| r.class.name }.join(' and a ')}; say which: #{label} (#{found.first.class.name})"
          end

          found.first
        end

        def [](label) = @records.fetch(label.to_s, []).first
      end

      # Where a seed set loads per tenant (partitia-tenanted), or into the current database.
      module Tenancy
        def self.detect
          if defined?(::ActiveRecord::Tenanted) && defined?(Partitia::Tenanted::Tenant) && ::ActiveRecord::Tenanted.connection_class
            Tenanted.new
          else
            None.new
          end
        end

        # No partitia-tenanted: the set names no tenants and loads into the app's database
        class None
          def each(tenants)
            raise Error, "seed.yml names tenants (#{tenants.map { |t| t['subdomain'] }.join(', ')}) but the app is not tenanted (partitia-tenanted)" if tenants.any?

            yield nil
          end
        end

        # Each tenant of seed.yml is found by subdomain or created as an app creates one
        # (Partitia::Tenanted::Tenant: after_create_commit provisions its database and runs
        # after_provision), and loaded once it is ready. No tenants: the current tenant.
        class Tenanted
          REQUIRED = %w[name subdomain owner_email].freeze

          # ready: callable (handle) -> whether the tenant's database is ready (default:
          # activerecord-tenanted's tenant_exist?, which is true once it is migrated)
          def initialize(timeout: 60, interval: 0.2, ready: nil)
            @timeout = timeout
            @interval = interval
            @ready = ready || ->(handle) { connection_class.tenant_exist?(handle) }
          end

          def each(tenants)
            return yield(nil) if tenants.empty?

            tenants.each do |spec|
              missing = REQUIRED - spec.keys
              raise FormatError, "seed.yml: a tenant has #{REQUIRED.join(', ')} (#{spec.inspect} misses #{missing.join(', ')})" if missing.any?

              tenant = Partitia::Tenanted::Tenant.find_by(subdomain: spec["subdomain"]) ||
                       Partitia::Tenanted::Tenant.create!(spec.slice(*REQUIRED))
              wait_until_ready(tenant.handle)
              connection_class.with_tenant(tenant.handle) { yield spec["subdomain"] }
            end
          end

          private

          def connection_class = ::ActiveRecord::Tenanted.connection_class

          # Provisioning runs after the row commits; a slow (or later, a queued) one is waited for
          def wait_until_ready(handle)
            deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + @timeout
            until @ready.call(handle)
              raise Error, "tenant #{handle} was not ready after #{@timeout}s" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

              sleep @interval
            end
          end
        end
      end

      # Loads one seed set (Seeds.load)
      class Loader
        attr_reader :path, :config

        # schemas: the Schemas to read files with (default Seeds.schemas); tenancy: where to load
        # (default Tenancy.detect); env: the Rails environment (the sign-in guard); logger.
        def initialize(path, schemas: nil, tenancy: nil, env: nil, logger: nil)
          @path = Pathname.new(path.to_s).expand_path
          raise Error, "no seed set at #{@path} (a directory with #{SET_FILE})" unless @path.join(SET_FILE).file?

          @schemas = schemas
          @tenancy = tenancy
          @env = (env || (::Rails.env if defined?(::Rails) && ::Rails.respond_to?(:env)) || ENV["RAILS_ENV"] || "development").to_s
          @logger = logger
          @config = read_config
        end

        def load
          entries = ordered_entries
          check_files!(entries)
          result = Result.new
          (@tenancy || Tenancy.detect).each(config.fetch("tenants")) do |tenant|
            labels = Labels.new
            entries.each { |entry| load_file(entry, labels, result, tenant) }
            run_factories(labels) if path.join(FACTORIES_FILE).file?
            sign_in(labels, result, entries)
          end
          result.sign_in.uniq!
          result
        end

        private

        def schemas = @schemas ||= Seeds.schemas

        def read_config
          data = Seeds.read_yaml(path.join(SET_FILE))
          raise FormatError, "#{path.join(SET_FILE)}: format: #{FORMAT} (this loader's), got #{data['format'].inspect}" unless data.is_a?(Hash) && data["format"] == FORMAT

          sign_in = data["sign_in"]
          sign_in = { "method" => sign_in } if sign_in.is_a?(String) || sign_in.nil?
          sign_in["method"] = (sign_in["method"] || "none").to_s
          sign_in["people"] = (sign_in["people"] || "people").to_s
          unless SIGN_IN_METHODS.include?(sign_in["method"])
            raise FormatError, "#{SET_FILE}: sign_in is #{SIGN_IN_METHODS.join(' or ')}, not #{sign_in['method']}"
          end
          if sign_in["method"] == "identity_by_email"
            unless SIGN_IN_ENVS.include?(@env)
              raise SignInRefused, "#{SET_FILE}: sign_in identity_by_email links identities by email, for development only; refused in #{@env}"
            end
            raise FormatError, "#{SET_FILE}: sign_in identity_by_email needs an issuer (the IdP's)" if sign_in["issuer"].blank?
          end

          tenants = Array(data["tenants"]).map { |tenant| tenant.to_h.stringify_keys }
          data.merge("tenants" => tenants, "sign_in" => sign_in)
        end

        # Root files (people.yml) first, then each owner's files, owners in Seeds.schemas order
        def ordered_entries
          all = schemas.flat_map(&:entries)
          all.group_by(&:file).each do |file, claims|
            raise FormatError, "#{file} is in more than one seed schema (#{claims.map(&:owner).join(', ')})" if claims.size > 1
          end
          all.select(&:root?) + all.reject(&:root?)
        end

        def check_files!(entries)
          known = entries.map(&:file)
          files = Dir.glob("**/*", base: path.to_s).reject { |file| path.join(file).directory? }
          unknown = files.reject do |file|
            [ SET_FILE, FACTORIES_FILE ].include?(file) || file.end_with?(".md") ||
              (file.end_with?(".yml") && known.include?(file.delete_suffix(".yml")))
          end
          return if unknown.empty?

          raise UnknownFile, "#{path}: no seed schema reads #{unknown.join(', ')} (the files the schemas know: #{known.join(', ')})"
        end

        def load_file(entry, labels, result, tenant)
          file = path.join("#{entry.file}.yml")
          return unless file.file?

          rows = Seeds.read_yaml(file)
          raise FormatError, "#{file}: label => attributes" unless rows.is_a?(Hash)

          model = entry.model
          rows.each do |label, row|
            where = "#{entry.file}.yml #{label}"
            raise FormatError, "#{where}: attributes, not #{row.inspect}" unless row.nil? || row.is_a?(Hash)

            record, outcome = upsert(model, entry, row || {}, labels, where)
            labels.add(label.to_s, record, where: where)
            result.count(tenant, entry.file, outcome)
          end
        end

        # Found by its natural key (the entry's keys the row has in full, in order), updated
        # with the row; else created. Saved through the model, so validations and callbacks run.
        def upsert(model, entry, row, labels, where)
          meta, row = row.partition { |key, _| key.to_s.start_with?("_") }.map(&:to_h)
          attributes = resolve(model, row, labels, where)
          keys = entry.keys.select { |names| names.all? { |name| attributes.key?(name) && !attributes[name].nil? } }
          raise UnknownKey, "#{where}: no natural key (#{entry.keys.map { |k| k.join(' + ') }.join(' or ')})" if keys.empty?

          record = find_by_keys(model, keys, attributes, where) || model.new
          as_actor(meta["_actor"], labels, where) do
            record.assign_attributes(attributes)
            outcome = record.new_record? ? :created : (record.has_changes_to_save? ? :updated : :unchanged)
            record.save! unless outcome == :unchanged
            [ record, outcome ]
          end
        rescue ActiveModel::UnknownAttributeError => e
          raise UnknownKey, "#{where}: #{model.name} has no attribute #{e.attribute}"
        rescue ActiveRecord::RecordInvalid => e
          raise Error, "#{where}: #{e.message}"
        end

        # The record the first of the row's keys finds (a key the row has in full: a callback may
        # have changed the stored value, so the next one is tried)
        def find_by_keys(model, keys, attributes, where)
          keys.each do |key|
            matches = model.where(key.to_h { |name| [ name, attributes[name] ] }).limit(2).to_a
            raise UnknownKey, "#{where}: #{key.join(' + ')} matches more than one #{model.name}" if matches.size > 1
            return matches.first if matches.any?
          end
          nil
        end

        # Associations by label (belongs_to: one label; has_many: a list), the rest as given
        def resolve(model, row, labels, where)
          row.to_h do |name, value|
            name = name.to_s
            reflection = model.reflect_on_association(name)
            next [ name, value ] if reflection.nil? || value.nil?

            if reflection.collection?
              [ name, Array(value).map { |label| labels.fetch(label, reflection.klass, where: where) } ]
            else
              [ name, labels.fetch(value, (reflection.klass unless reflection.polymorphic?), where: where) ]
            end
          end
        end

        # _actor: <label>, the record a row is saved as (Partitia::Support::Current.actor: who
        # created it, for Recorded)
        def as_actor(label, labels, where, &block)
          return yield unless label && defined?(Partitia::Support::Current)

          Partitia::Support::Current.set(actor: labels.fetch(label, nil, where: where), &block)
        end

        def run_factories(labels)
          begin
            require "factory_bot"
          rescue LoadError
            raise Error, "#{path.join(FACTORIES_FILE)} needs factory_bot in the app's bundle"
          end
          Factories.load_definitions
          Factories.new(labels).instance_eval(File.read(path.join(FACTORIES_FILE)), path.join(FACTORIES_FILE).to_s)
        end

        # identity_by_email: each person of sign_in.people (people.yml) with an email gets an
        # identity link (issuer, subject: their email), so an IdP that says sub = email signs
        # them in as that person (development only). Every load reports who signs in.
        def sign_in(labels, result, entries)
          options = config["sign_in"]
          return if options["method"] == "none"

          entry = entries.find { |e| e.file == options["people"] } or
            raise UnknownFile, "#{SET_FILE}: sign_in.people is #{options['people']}, which no seed schema reads"
          file = path.join("#{entry.file}.yml")
          return unless file.file?

          Seeds.read_yaml(file).each_key do |label|
            person = labels.fetch(label.to_s, nil, where: "#{entry.file}.yml #{label}")
            email = person.try(:email).presence or next
            unless person.respond_to?(:identity_links)
              raise Error, "#{SET_FILE}: sign_in identity_by_email links identities, and #{person.class.name} has none (people are Partitia::Iam::HumanPrincipal)"
            end

            person.identity_links.find_or_create_by!(issuer: options["issuer"], subject: email)
            result.sign_in << [ label.to_s, email ]
          end
        end
      end

      # factories.rb runs in one of these: FactoryBot's create, create_list, build...; label(:yann)
      # for a record of the set; top_up for bulk data that stays idempotent.
      class Factories
        def self.load_definitions
          paths = Partitia::Support.factory_paths.map(&:to_s)
          missing = paths - FactoryBot.definition_file_paths.map(&:to_s)
          if missing.any?
            FactoryBot.definition_file_paths = FactoryBot.definition_file_paths + missing
            FactoryBot.factories.any? ? FactoryBot.reload : FactoryBot.find_definitions
          elsif FactoryBot.factories.none?
            FactoryBot.find_definitions
          end
        end

        def initialize(labels)
          @labels = labels
          singleton_class.include(FactoryBot::Syntax::Methods)
        end

        def label(name) = @labels[name] || raise(UnknownLabel, "#{FACTORIES_FILE}: no record labelled #{name}")

        # create_list up to `count` records of the factory's model that have `attributes`: a second
        # run makes none
        def top_up(factory, count, **attributes)
          model = FactoryBot.factories.find(factory).build_class
          missing = count - model.where(attributes).count
          missing.positive? ? create_list(factory, missing, **attributes) : []
        end
      end
    end
  end
end
