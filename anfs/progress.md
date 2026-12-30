# partitia-anfs — progress

The person asked for this engine on 2026-12-23 (anfs-qprbt, anfs-g61vs) and was away while it
was built; every choice below was the builder's (Claude), made the smallest and most reversible
way, for the person's review.

Partitia moved its plans and the gems' progress logs to the cnfs docs repo (cnfs-io/docs,
`units/<gem>.md`, `units/<gem>.progress.md`; AGENTS.md: "never a plan file here"). The task
asked for this file and for ROADMAP entries, and the builder was not to write to other cnfs
repos: this file holds both until the person moves them (`units/anfs.md`, its progress log and
the ROADMAP lines below).

## 2026-12-27: a thin adapter over anfs-model (anfs-sbfx0)

anfs moved the models down (anfs-io/docs anfs-sbfx0, agreed with the person): `anfs-model`, in
anfs-io/sdk beside the SDK, generates an ActiveModel model per noun of the toolkit API
(`Anfs::Space`, `Anfs::Item`, ...: where, find, create, save, destroy, errors, stale edits). The
engine's five models and `Resource` went; it keeps the config, the one client, the grant checked
before a write (`Partitia::Anfs.gateway`, the models' client), a span per call, a Rails.event per
write, and the HTTP statuses of the models' errors. Its own error classes went (the models need
the SDK's), as did `partitia_anfs.space` (a model is given its `space:`). Questions and documents
are the SDK's methods (no show: no model). The wim split (dsm's items are wim's) comes with it:
the models call `wim.item.*`.

## 2026-12-23: the first cut

What it is: `Partitia::Anfs`, a headless engine over anfs-sdk 0.51.0.dev.7. Models for spaces
(wsm), items, questions and documents (dsm) and reports (rsm's documents), reads first, writes
under the write grant; one shared SDK client per process; anyway_config; the SDK's errors mapped
to the engine's and to HTTP statuses; `partitia:anfs:install`; `Partitia::Anfs::TestHelper` for
hosts' tests.

Proven:

- `bin/rails test`: 74 runs, 230 assertions, 0 failures (the unit tests on the SDK's
  Transport::Fake, no anfs reached; the live test against this Mac's anfsd, read grant, reads
  only: 6 tests, ~21 s). `bin/rubocop`: no offenses. `cnfs engine check anfs`: every check but
  §10 CI matrix (below).
- A fresh `rails new --minimal` app (scratchpad, not kept): the gems by path, the installer
  twice (the second run left `git status` clean), `db:prepare`, `rails server`, real requests
  over this Mac's socket with no config (the default): `/spaces` 200, `/spaces/anfs` 200,
  a space's draft plans 200, an item 200, a missing item 404, a missing space 404, reports
  200; a write under the read grant refused before any request.

### Decisions (for review)

1. **Based on origin/main (v0.2.0), not the local main.** The partitia clone's main was 82
   commits behind origin (wsm never pulls); the branch was cut from `origin/main`, so the
   fast-forward brings local main up to origin and this commit on top. Undo: `git reset` main
   to `9e8fef6`.
2. **Minitest, test/dummy** (support D10), not RSpec as the brief said: the repo moved.
3. **anfs-g61vs's questions, taken:** Q1 the toolkit API as the one contract, the SDK anfs's, the
   engine cnfs's; Q2 same host first (the machine's socket by default; url + token for
   another); Q3 the verbs spaces, records (items, questions, documents), reports, people; Q4
   verbs only, no events (S9 waits); Q5 not this engine's to answer.
4. **People: none.** hrm is not open to the toolkit API (rpc.discover lists agm anfs chorus cxm
   dsm pcm pmm ppm psm rpc stm tsm wsm). **Reports: read only**, as the documents of type
   `report` rsm writes into a store (dsm doc); rsm itself is not on the API.
5. **One shared client at the configured grant** (`grant: read` by default), not a client per
   request, nor a read client and a write client: the SDK's socket is kept and thread-safe. A
   write under read raises `Refused` locally, before any request.
6. **Default url: none, the SDK's `socket: true`** (macOS 127.0.0.1 + the port and token files;
   Linux the unix socket per grant), so an app on an anfs machine works with no config, as
   §4's "endpoints default to the service a developer runs". `token` is a secret
   (credentials/ENV only); `token_file` is passed to the SDK, never read.
7. **`exec:` urls refused** (the coordinator's finding about support's Shell, 2026-12-23): the
   engine starts no process; the SDK's pipe would inherit the app's environment.
8. **Timeout 15 s**, not the SDK's 90 (a Puma thread); writes that commit may need more
   (`PARTITIA_ANFS_TIMEOUT`).
9. **Models are ActiveModel POROs**, nothing cached; `Resource.from` keeps only the attributes it
   knows (a new field in a result is compatible).
10. **NotFound by a second call**: a show's exit 1 is "not there" or any failure; the engine lists
    to tell which, only on failure.
11. **Rails.event on writes** (`anfs.<record>.<verb>`, §7), the engine's short name `anfs`. These
    are partitia's events, not anfs's bus (Q4 is about the bus).
12. **anfs-sdk by path** in the Gemfile (`~/spaces/anfs/sdk/ruby`, `ANFS_SDK_PATH` for another):
    gem-local has no gems linked on this Mac and the SDK is on no gem server. The lockfile
    records the absolute path. The gemspec pins `~> 0.51.0.dev` (the anfs line it was built
    for). **Not in CI's matrices** (nor dependabot's): CI cannot reach the SDK, so
    `cnfs engine check anfs` fails §10 CI matrix until anfs-sdk is published (the cnfs gem
    server, or a git source if anfs-io/sdk is public). Add `anfs` back to both `gem: [...]`
    lines then.
13. **Spaces' writes: `Space.create` (wsm new, `yes: true`, `commit: true`)** only; no install or
    remove. Documents: no writes (dsm new doc commits nothing; below).
14. **The scaffold's controllers, helpers, jobs, mailers, ApplicationRecord, routes and rake
    file removed**: no routes, tables or views; the installer mounts nothing.

### ROADMAP entries (for cnfs-io/docs' ROADMAP.md)

- partitia-anfs, first cut (2026-12-23): the toolkit API's models over anfs-sdk, read grant,
  same host; proven in a fresh app against this Mac's anfsd. Next: CI once anfs-sdk is
  published; people when hrm opens to the API; reports' writes when rsm does; events with S9;
  remote (another host) with anfs's layer 5 work; a ui gem's screens over it (ADR 0008:
  a sibling, `ui-anfs` or appwork's) when an app asks.

## For the anfs side (anfs-qprbt): what the SDK and the API lack

1. **hrm and rsm are not on the toolkit API** (`MethodNotFound: not a toolkit tool`): no people,
   no seats, no report runs from an app. They need `meta: {rpc: true}` and stubs.
2. **No not-found code.** `wsm show` and `dsm show` of something absent fail as `CallFailed`
   exit 1, as any failure does; a client lists a second time to tell. A code (or exit 66,
   EX_NOINPUT, mapped to a `NotFound`) would do.
3. **dsm new item and dsm new doc commit nothing** ("commit it with your other paths"): from an
   app there are no other paths, so an item created through the API stays uncommitted in the
   store. `dsm state`, `ask`, `answer` and `wsm new` commit; `new item` wants `--commit`.
4. **Undeclared results:** `dsm question` (rows) and the actions (`dsm new item`, `dsm ask`,
   `dsm state`, `wsm new`) return untyped JSON; their `--json` shapes are documented in prose
   only (`{id, path, url}`, `{id, path, round, questions, commit, url}`). Declaring them would
   type them.
5. **`dsm show`'s `path` of a document is the file's (absolute); `dsm doc`'s is the store's
   (relative).** The engine keeps the store's.
6. **Who acts:** `dsm ask`/`answer` take `by:`; without it the actor is anfsd's user. An app
   acting for a signed-in person has to say so on every write; `dsm state` and `dsm new item`
   take no `by:` at all.
7. **Latency:** each verb runs its tool as a process: the fresh app's requests took 0.8–4.8 s
   each on this Mac (an item's show the slowest). Fine for a job, slow for a page.
8. **The `Exec` transport inherits the whole environment** (`Open3.popen3(@env, *argv)` merges
   over the parent's): an app using `exec: true` hands its secrets to `anfs rpc`. The SDK's own
   docs could say so, or start it with `unsetenv_others: true` and a minimal env.
9. **anfs-sdk is on no gem server**, so no CI can bundle a consumer; gem-local links nothing on
   this Mac.
10. **The SDK has no table of the params marked `x-anfs-sensitive`** (cnfs-2r0u, 2026-12-30). It
   would be generated as `WRITE_IF` is: `SENSITIVE = { "anfs.subscription.create" => ["auth"] }`.
   `Grants#sensitive` then reads it for the methods the SDK knows; until then a write's event masks
   those by name only (a lookup costs 1.3 to 2 s, on the first write of each method in each process).

## For partitia and cnfs (not changed here)

1. **support's Shell passes the app's whole environment to every program it starts** (the
   coordinator's finding from another evaluation). On origin/main (v0.2.0) `Partitia::Support::Shell`
   is gone (8456281, "delete Shell, Storable and YamlSerializable"); it is still in the local
   main this merge fast-forwards past. partitia-anfs never used it and starts no process.
2. **`cnfs` does not run on this Mac:** it sources `~/.local/lib/anfs/paths.sh`, which anfs's core
   no longer installs (the libraries are in the kernel source's `distro/lib/anfs`). `cnfs
   engine new` was run as cnfs runs it (partitia-dev's EngineGenerator, `--layer partitia`) and
   `cnfs engine check` from a scratch copy pointing at the kernel's libraries.
3. **The engine generator writes `VERSION = "0.1.0"`** in a new gem's version.rb; the repo is at
   0.2.0 lockstep (fixed here by hand).
4. **CHANGELOG's lockstep list** names the six gems; partitia-anfs is added under Unreleased.
