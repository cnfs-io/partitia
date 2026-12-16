namespace :partitia do
  # bin/rails "partitia:seed[db/seeds/default]": load a seed set (Partitia::Support::Seeds) into
  # the app, per tenant when seed.yml names tenants. Re-runnable: records are upserted by their
  # natural key. The path is relative to the app (default db/seeds/default, or SEED_SET).
  desc "Load a seed set (default db/seeds/default): partitia:seed[path]"
  task :seed, [ :path ] => :environment do |_task, args|
    path = Rails.root.join(args[:path].presence || ENV["SEED_SET"].presence || "db/seeds/default")
    result = Partitia::Support::Seeds.load(path)
    result.lines.each { |line| puts line }
    # Tagged for cnfs seed, which makes the IdP's users: who signs in, by email
    result.sign_in.each { |label, email| puts [ "partitia:seed:sign_in", label, email ].join("\t") }
  end
end
