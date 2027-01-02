# partitia-anfs

`Partitia::Anfs`: anfs's records in a Rails app. A thin adapter over
[anfs-model](https://github.com/anfs-io/sdk/tree/main/model), anfs's own ActiveModel models of its
toolkit API (`anfs rpc`), and [anfs-sdk](https://github.com/anfs-io/sdk/tree/main/ruby), its Ruby
client: anfs ships the models (`Anfs::Space`, `Anfs::Model::Dsm::Item`, one per noun, generated from the API);
this engine gives them the app's client and config, checks the grant before a write leaves, makes
each call a span and each write a `Rails.event`, and maps their errors to HTTP statuses. It owns
no models, tables, routes or views (ARCHITECTURE §8).

The contract is anfs's toolkit API, the client and the models anfs's, the adapter cnfs's
(anfs-g61vs, anfs-sbfx0).

## Install

```ruby
gem "partitia-anfs"
gem "anfs-sdk"     # on no gem server yet: path: "~/.local/share/gems/anfs-sdk" (gem-local's link of anfs-io/sdk's ruby/)
gem "anfs-model"   # the same: path: "~/.local/share/gems/anfs-model" (its model/)
```

```sh
bin/rails generate partitia:anfs:install
```

The generator writes `config/partitia_anfs.yml` (grant read, timeout; no url, no token) when it
is absent, and says what is left. A second run changes nothing and asks nothing.

## Use

```ruby
Anfs::Space.where(organization: "anfs")                     # wsm.space.list(spec: "anfs/"): a Relation
space = Anfs::Space.find("anfs")                            # wsm.space.show: dir, repos, skills, space.yml
space.children                                              # the spaces one segment under its path
page = Anfs::Model::Dsm::Item.where(space: "anfs", state: "ready").limit(50).offset(100)
page.total; page.next_cursor                                # the page dsm made
item = Anfs::Model::Dsm::Item.find("anfs-g61vs", space: "anfs")         # dsm.item.show: body, sections

# under the write grant
Anfs::Model::Dsm::Item.create(space: "anfs", title: "Quote for acme", kind: "task")   # dsm.item.create
item.state = "done"; item.save                              # dsm.item.update id state=done: false and
                                                            # item.errors when dsm refuses it
Partitia::Anfs.client.dsm.question.list(space: "anfs")      # the SDK itself, for a noun no model has
```

What the models are (their grammar, relations, errors and stale edits): anfs-model's README. The
engine sets `Anfs::Model.client` to its gateway (`Partitia::Anfs.gateway`) when it loads, so a
model in the app calls the app's client. Each call is a span, `partitia_anfs.<noun>.<verb>` (with
the method: `partitia_anfs.item.update`, `dsm.item.update`); each write that succeeded a
`Rails.event`: `anfs.<noun>.<past>` (`anfs.item.updated`, `anfs.space.created`), with its method
and params. What is sensitive among them is `[FILTERED]`, by the app's `filter_parameters` and the
family's names (support's `RedactionConfig`): a param, a nested value, and the value of a
`KEY=VALUE` assignment; and the params anfs marks `x-anfs-sensitive`
(`anfs.subscription.create`'s `auth`): the SDK's table (`SDK::SENSITIVE`), or, of a tool the SDK does
not know, anfs's schema.

A method is a read or a write by its grant (`Partitia::Anfs::Grants`): the SDK's (`SDK.grant_of`: a
read given the param that makes it one, `pcm.container.logs` with `follow`, is a write), and for a
method it does not know (a tool opened by its own package) `rpc.discover`'s of that method, asked for
by its first call (it takes anfs a second or two) and kept; one anfs did not say is asked for again
once a minute at most. A terminal's method, an unknown one and a failed lookup are writes.

A space's documents have a model too (`Anfs::Model::Dsm::Document`). Its questions
(`dsm record question list`) have no show, so no model: they are the SDK's methods (`Partitia::Anfs.client.dsm...`). People (hrm) and reports'
writes (agm routine run) are not open to the toolkit API yet (progress.md, "For the anfs side").

## Configuration

`Partitia::Anfs::Config` (`config_name :partitia_anfs`): `config/partitia_anfs.yml`, then
`credentials.partitia_anfs`, then `PARTITIA_ANFS_*`.

| Setting | Default | |
|---|---|---|
| `url` | none: this machine's socket, as the SDK finds it | macOS: `tcp://127.0.0.1` at `$ANFS_STATE_HOME/rpc/port` (47100), the token `rpc/token.<grant>`; Linux: `$XDG_RUNTIME_DIR/anfs/rpc.sock` (`rpc-write.sock`). Else `tcp://host:port` or `unix:///path`; never `exec:` (below) |
| `token_file` | none | for `url`: the SDK reads it, the engine never does |
| `token` | none | a secret: credentials or `PARTITIA_ANFS_TOKEN` only. In a pcm container (`toolkit:`), map `ANFS_RPC_URL`/`ANFS_RPC_TOKEN` to `PARTITIA_ANFS_URL`/`PARTITIA_ANFS_TOKEN` |
| `grant` | `read` | or `write`: the token's, and what the models may do. A write under `read` raises `Refused` before any request |
| `timeout` | 15 | seconds the app waits for a call (the SDK's own is 90; a Puma thread should not wait that long). anfs's limit on the call is no setting: a call known to be long gives its own param, `rpc_timeout` (seconds), and the client waits that and 5 s more |
| `version_check` | true | anfs-sdk's check that the anfs reached is of its line (0.52); false for development against another |

**One client per process**, shared by every thread (`Partitia::Anfs.client`): the SDK's socket
is one kept connection, several requests in flight, reconnecting after a drop, 30 s idle or a
fork (Puma's workers each build their own on first use). `Partitia::Anfs.reset!` closes it; a
code reload in development does too, so a config change takes effect.

**No process is started.** `url: exec:...` (the SDK's pipe to `anfs rpc`) is refused: the
SDK's pipe would inherit the app's whole environment, its secrets too.

## Errors

The models' errors are anfs-model's and the SDK's, as they are: a model needs them so (a refusal
is its `errors`, a stale edit `StaleObjectError`). What a controller lets through answers its HTTP
status (`rescue_responses`, `Partitia::Anfs::RESCUE_RESPONSES`):

| Error | HTTP |
|---|---|
| `Anfs::Model::RecordNotFound`, `Anfs::SDK::NotFound` (66); `Anfs::Model::StoreNotReachable`, `Anfs::SDK::NoStore` (68) | 404 |
| `Anfs::Model::UnknownFilter`, `Anfs::SDK::InvalidParams`, `Anfs::SDK::UsedWrongly` (64) | 400 |
| `Anfs::SDK::Refused` (a write under the read grant: anfs's, or the engine's before any request), `Anfs::SDK::Unauthorized` | 403 |
| `Anfs::Model::StaleObjectError`, `Anfs::SDK::Stale` (75) | 409 |
| `Anfs::Model::RecordInvalid` (`save!`) | 422 |
| `Anfs::SDK::ConnectionError`, `Timeout`, `Incompatible` | 503 |

`Partitia::Anfs::ConfigurationError`: a grant or url the config cannot take.

## Tests

A host's tests answer anfs in process (anfs-sdk's `Transport::Fake`), no socket:

```ruby
require "partitia/anfs/test_helper"
class ActiveSupport::TestCase
  include Partitia::Anfs::TestHelper
end

fake = stub_anfs("wsm.space.list" => [ { "space" => "acme", "status" => "ok" } ])
stub_anfs(grant: "write") { |method, params, streaming| ... }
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
- **The models are anfs's** (anfs-sbfx0): ActiveModel over the SDK, generated from the API's
  grammar, the same for anfs's ui, IRB and this engine; the engine keeps only what is Rails'
  (config, spans, events, HTTP statuses). A rename in anfs is a generate there, not a patch here.

## License

MIT.
