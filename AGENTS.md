# AGENTS.md — partitia

The Rails engines CNFS apps are built from: support, dev, telemetry, tenanted, iam, cognito, ui.
One gem per directory (`<dir>/partitia-<dir>.gemspec`, module `Partitia::<Name>`).

Read first:

- `ROADMAP.md` — where this is going, the decisions already made, and per destination what an
  agent needs to know.
- `ARCHITECTURE.md` — the layers and the engine contract every engine meets; `DIAGRAMS.md` pictures them.
- `<gem>/AGENTS.md` where a gem has one, then its `README.md` and `progress.md`.
- ADRs: the docs repo beside this one (`../doc/adrs`); `../doc/archive/` is history, not
  maintained.

Working here:

- Each gem stands alone: `cd <gem> && bundle exec rspec`, `bin/rubocop`. Siblings resolve
  through Gemfile `path:` entries; from elsewhere through gem-local.
- Apps and engines are made and run with `cnfs`: `cnfs new`, `cnfs server`, `cnfs engine new`.
- Check RubyGems before building a utility. Before writing general-purpose infrastructure
  (soft delete, auditing and versioning, state machines, pagination, money, search, rate
  limiting, file handling, ...), look for a maintained gem: a release within about 18 months,
  an active repository, a manageable issue count, broad use. Prefer it over our own code
  unless it conflicts with a partitia convention (events, Phlex screens, engine boundaries) or
  costs more than it saves. Prefer database-agnostic gems: our apps run SQLite
  (activerecord-tenanted supports only SQLite). Record the choice and the alternatives
  weighed in the gem's README or ROADMAP, including a decision to build it ourselves.
- Avoid `default_scope`: it applies everywhere unseen (associations, joins, counts,
  validations) and `unscoped` drops every scope. Use a named scope, called where it applies.
- Commit to main; the person reviews and pushes.
