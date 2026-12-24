# AGENTS.md — partitia-anfs

anfs's toolkit API in Rails idioms, over anfs-sdk: spaces, items, questions, documents and
reports as ActiveModel models. Read README.md (use, config, errors, decisions) and progress.md.

- Module `Partitia::Anfs`, require `partitia/anfs`, installer `partitia:anfs:install`. No tables,
  routes or views (headless, §8).
- Inside `Partitia`, a bare `Anfs` is this module: the SDK is `::Anfs::SDK` (or `Partitia::Anfs::SDK`).
- The SDK is anfs's (anfs-io/sdk; the Gemfile's path is `ANFS_SDK_PATH`, else gem-local's link
  `~/.local/share/gems/anfs-sdk`). Never change it from here: what it lacks goes to progress.md, "For the anfs
  side".
- Tests are Minitest (`bin/rails test`). Unit tests stub anfs with `stub_anfs`
  (Partitia::Anfs::TestHelper, the SDK's Transport::Fake); an unstubbed call fails. The live test
  reads this machine's anfs under the read grant: never a write against it.
- Every model verb goes through `Resource.anfs` (span, errors translated) or `Resource.write`
  (the write grant first). Never start a process (`exec:`): the SDK's pipe inherits the app's
  environment.
- The engine contract is partitia's `ARCHITECTURE.md`; `cnfs engine check anfs` holds it to it.
- No `default_scope`; no JavaScript in the engine.
