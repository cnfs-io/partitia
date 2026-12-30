# AGENTS.md — partitia-anfs

anfs's records in a Rails app: a thin adapter over anfs-model (anfs's ActiveModel models of its
toolkit API) and anfs-sdk. Read README.md (use, config, errors, decisions) and progress.md.

- Module `Partitia::Anfs`, require `partitia/anfs`, installer `partitia:anfs:install`. No tables,
  routes or views (headless, §8).
- Inside `Partitia`, a bare `Anfs` is this module: the SDK is `::Anfs::SDK` (or `Partitia::Anfs::SDK`).
- The SDK and the models are anfs's (anfs-io/sdk's ruby/ and model/; the Gemfile's paths are
  `ANFS_SDK_PATH` and `ANFS_MODEL_PATH`, else gem-local's links `~/.local/share/gems/anfs-sdk` and
  `anfs-model`). Never change them from here, and never add a model here: what they lack goes to
  progress.md, "For the anfs side".
- Tests are Minitest (`bin/rails test`). Unit tests stub anfs with `stub_anfs`
  (Partitia::Anfs::TestHelper, the SDK's Transport::Fake); an unstubbed call fails. The live test
  reads this machine's anfs under the read grant: never a write against it.
- Every model's call goes through `Partitia::Anfs.gateway` (`Anfs::Model.client`: the write grant
  first, a span, a Rails.event per write, its sensitive params masked). What is a write, only
  `Partitia::Anfs.grants` says (the SDK's `grant_of`, else `rpc.discover` of that method). Never start a process
  (`exec:`): the SDK's pipe inherits the app's environment.
- The engine contract is partitia's `ARCHITECTURE.md`; `cnfs engine check anfs` holds it to it.
- `test/dummy` is a host app with pages over anfs's records (its README): its models, views,
  JavaScript and gems are the dummy's (the Gemfile), never the engine's or its gemspec's.
- No `default_scope`; no JavaScript in the engine.
