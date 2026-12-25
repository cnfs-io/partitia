# partitia-anfs

`Partitia::Anfs`: anfs's toolkit API (`anfs rpc`) in Rails idioms. A headless engine over
[anfs-sdk](https://github.com/anfs-io/sdk/tree/main/ruby), the Ruby client anfs ships for its
toolkit API: the app reads (and, with the write grant, changes) the anfs on its host — its
spaces, the items, questions and documents of their docs stores, and the reports rsm writes
there — as ActiveModel models. It owns no tables, routes or views (ARCHITECTURE §8).

The contract is anfs's toolkit API, the client anfs's, the engine cnfs's (anfs-g61vs).

## Install

```ruby
gem "partitia-anfs"
gem "anfs-sdk"   # on no gem server yet: path: "~/.local/share/gems/anfs-sdk" (gem-local's link of anfs-io/sdk)
```

```sh
bin/rails generate partitia:anfs:install
```

The generator writes `config/partitia_anfs.yml` (grant read, timeout; no url, no token) when it
is absent, and says what is left. A second run changes nothing and asks nothing.

## Use

```ruby
Partitia::Anfs::Space.all                                   # wsm list
space = Partitia::Anfs::Space.find("anfs")                  # wsm show: dir, repos, skills, space.yml
space.items(state: "draft", kind: "plan")                   # dsm list (its filters are globs)
page = Partitia::Anfs::Item.where(space: "anfs", state: "ready", limit: 50, offset: 100)
page.total; page.offset; page.next_cursor                   # a page dsm made (anfs-sdk's Page of items)
item = Partitia::Anfs::Item.find("anfs-g61vs", space: "anfs")   # dsm show: body, sections
item.questions                                              # dsm question list
Partitia::Anfs::Document.where(space: "anfs", type: "adr")  # dsm doc list
Partitia::Anfs::Report.where(space: "anfs")                 # the documents of type report

# under the write grant
Partitia::Anfs::Item.create(space: "anfs", title: "Quote for acme", kind: "task")   # dsm create
item.update_state("done", note: "sent")                     # dsm update <id> state=done, committed by dsm
item.ask("Discount?", type: "bool", by: "human:sales")      # dsm ask
question.answer(true, note: "10%")                          # dsm answer
Partitia::Anfs::Space.create("acme/marketing")              # wsm create, from every tool's defaults

Partitia::Anfs.client.pmm.list                              # the SDK itself, for a verb no model has
```

| Model | Reads | Writes (grant write) | Key |
|---|---|---|---|
| `Space` | `all(**filters)`, `find(name)`, `find_by(name:)` | `create(name, answers:)` | `name` (wsm's space, `org/path`) |
| `Item` | `where(space:, **filters)`, `find(id, space:)` | `create(...)`, `#update_state`, `#ask` | `space`, `id` |
| `Question` | `where(space:, item:, state:)`, `find(item, id, space:)` | `ask(...)`, `#answer` | `space`, `item`, `id` (Q1) |
| `Document` | `where(space:, **filters)`, `find(path, space:)` | — | `space`, `path` (the store's) |
| `Report` | as `Document`, type `report` | — (rsm is not on the API yet) | as `Document` |

A model is what anfs said when it was read (`reload` reads it again); its attributes are typed
(dates, integers, booleans) from the SDK's typed results, and a field the engine does not know
is left out, so a new field in anfs's results is compatible. `space:` may be left out when
`partitia_anfs.space` is set. Each verb is a span, `partitia_anfs.<model>.<verb>` (with the
method: `wsm.space.list`); each write a `Rails.event`: `anfs.space.created`, `anfs.item.created`,
`anfs.item.state_changed`, `anfs.question.asked`, `anfs.question.answered`.

People (hrm) and reports' writes (rsm run) are not open to the toolkit API yet: there are no
models for them (progress.md, "For the anfs side").

## Configuration

`Partitia::Anfs::Config` (`config_name :partitia_anfs`): `config/partitia_anfs.yml`, then
`credentials.partitia_anfs`, then `PARTITIA_ANFS_*`.

| Setting | Default | |
|---|---|---|
| `url` | none: this machine's socket, as the SDK finds it | macOS: `tcp://127.0.0.1` at `$ANFS_STATE_HOME/rpc/port` (47100), the token `rpc/token.<grant>`; Linux: `$XDG_RUNTIME_DIR/anfs/rpc.sock` (`rpc-write.sock`). Else `tcp://host:port` or `unix:///path`; never `exec:` (below) |
| `token_file` | none | for `url`: the SDK reads it, the engine never does |
| `token` | none | a secret: credentials or `PARTITIA_ANFS_TOKEN` only. In a pcm container (`toolkit:`), map `ANFS_RPC_URL`/`ANFS_RPC_TOKEN` to `PARTITIA_ANFS_URL`/`PARTITIA_ANFS_TOKEN` |
| `grant` | `read` | or `write`: the token's, and what the models may do. A write under `read` raises `Refused` before any request |
| `space` | none | the space a model reads when given none |
| `timeout` | 15 | seconds a call may take (the SDK's own is 90; a Puma thread should not wait that long) |
| `version_check` | true | anfs-sdk's check that the anfs reached is of its line (0.52); false for development against another |

**One client per process**, shared by every thread (`Partitia::Anfs.client`): the SDK's socket
is one kept connection, several requests in flight, reconnecting after a drop, 30 s idle or a
fork (Puma's workers each build their own on first use). `Partitia::Anfs.reset!` closes it; a
code reload in development does too, so a config change takes effect.

**No process is started.** `url: exec:...` (the SDK's pipe to `anfs rpc`) is refused: the
SDK's pipe would inherit the app's whole environment, its secrets too.

## Errors

Every SDK error reaches the app as one of the engine's, its `cause` the SDK's:

| Engine | From the SDK | HTTP (rescue_responses) |
|---|---|---|
| `NotFound` | a show's exit 1 when a list says it is not there | 404 |
| `Refused` | `Refused` (-32002), or the engine's own under the read grant | 403 |
| `Unreachable`, `Timeout` | `ConnectionError`, `Timeout` | 503 |
| `Unauthorized` | `Unauthorized` (-32001) | |
| `Incompatible` | `Incompatible` (another anfs line) | |
| `VerbUnavailable` | `MethodNotFound` (this anfs does not open the verb) | |
| `InvalidRequest` | `InvalidParams`, `InvalidRequest`, `ParseError`, `UsedWrongly` (64) | |
| `Busy` | `Busy` (-32003) | |
| `NeedsTerminal` | `NeedsTerminal` (77): `command` is what a person runs | |
| `CallFailed` | any other exit N: `exit_code`, `command` | |
| `ConfigurationError` | a grant or url the config cannot take | |

## Tests

A host's tests answer anfs in process (anfs-sdk's `Transport::Fake`), no socket:

```ruby
require "partitia/anfs/test_helper"
class ActiveSupport::TestCase
  include Partitia::Anfs::TestHelper
end

fake = stub_anfs("wsm.space.list" => [ { "space" => "acme", "status" => "ok" } ])
stub_anfs(grant: "write", space: "acme") { |method, params, streaming| ... }
fake.asked   # what it was asked
```

Here: `bin/rails test` (`COVERAGE=1` for SimpleCov), `bin/rubocop`. The unit tests reach no
anfs (an unstubbed call fails the test). `test/integration/live_test.rb` runs against this
machine's anfs, read grant, reads only, when its API is reachable (tcp://127.0.0.1:47100, the
token file at `~/.local/state/anfs/rpc/token.read`; `PARTITIA_ANFS_LIVE_URL`, `_TOKEN_FILE`,
`_SPACE` for others); skipped in CI and with `PARTITIA_ANFS_LIVE=0`.

## Decisions

- **The SDK, not a client of our own.** anfs ships the client (anfs-g61vs); the engine adds
  Rails' idioms only. A verb no model has is `Partitia::Anfs.client`'s.
- **Same host first** (anfs-g61vs Q2): the machine's socket by default, a url and a token for
  another; remote access (the tailnet, the bus) is anfs's layer 5 work.
- **Verbs only, no events** (Q4): anfs's event bus waits for S9.
- **One shared client at one grant**, not one per request or per grant: the SDK's connection
  is kept and thread-safe; an app given the write token writes and reads with it.
- **Models are POROs on ActiveModel**, not ActiveRecord: anfs's files are the truth; nothing is
  cached or stored.
- **NotFound by asking twice.** anfs's show exits 1 for "not there" as for any failure; the
  engine lists to tell which (one extra call, only on failure).

## License

MIT.
