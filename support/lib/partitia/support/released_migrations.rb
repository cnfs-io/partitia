require "open3"

module Partitia
  module Support
    # A released migration never changes (ARCHITECTURE §5): it has run in apps, and an edit
    # would diverge from what their databases hold without a word. CI hashes every
    # db/*migrate/*.rb of the last release (the last tag; main before there is one) against
    # the working tree and fails on one edited or deleted. New migrations are free, and so are
    # a test app's (under test/ or spec/), and a whole gem removed from the repo.
    #
    #   ruby -I support/lib -r partitia/support/released_migrations \
    #     -e 'exit Partitia::Support::ReleasedMigrations.check'
    #
    # Plain Ruby and git, no Rails: it runs before any bundle.
    module ReleasedMigrations
      PATTERN = %r{(\A|/)db/[^/]*migrate/[^/]+\.rb\z}
      # A test app's migrations (test/dummy, spec/dummy) are not released
      TEST_APP = %r{(\A|/)(test|spec)/}

      Change = Struct.new(:path, :status)

      class << self
        # The release to compare with: the last tag reachable from HEAD, else main.
        def base(repo = Dir.pwd)
          tag, status = Open3.capture2("git", "-C", repo.to_s, "describe", "--tags", "--abbrev=0", err: File::NULL)
          status.success? && !tag.strip.empty? ? tag.strip : "main"
        end

        # The released migrations that changed (:changed) or are gone (:deleted).
        def changes(repo = Dir.pwd, base: self.base(repo))
          released(repo, base).filter_map do |path, blob|
            file = File.join(repo.to_s, path)
            # Gone with its gem (the folder that holds db/): not a change to a migration
            next (Change.new(path, :deleted) if File.directory?(File.join(repo.to_s, path[%r{\A(.*?)db/}, 1]))) unless File.file?(file)

            Change.new(path, :changed) unless git(repo, "hash-object", file).strip == blob
          end
        end

        # Prints what changed; 0 when nothing did, else 1.
        def check(repo = Dir.pwd, base: self.base(repo), out: $stdout)
          found = changes(repo, base: base)
          if found.empty?
            out.puts "released migrations unchanged since #{base}"
            return 0
          end

          out.puts "released migrations changed since #{base} (write a new migration instead):"
          found.each { |change| out.puts "  #{change.status}: #{change.path}" }
          1
        end

        private

        # path => blob id of every migration in the release
        def released(repo, base)
          git(repo, "ls-tree", "-r", "--full-tree", base).each_line.filter_map do |line|
            meta, path = line.chomp.split("\t", 2)
            next unless path&.match?(PATTERN) && !path.match?(TEST_APP)

            [ path, meta.split(" ")[2] ]
          end
        end

        def git(repo, *args)
          out, err, status = Open3.capture3("git", "-C", repo.to_s, *args)
          raise ArgumentError, "git #{args.join(' ')}: #{err.strip}" unless status.success?

          out
        end
      end
    end
  end
end
