# partitia-anfs's dummy

A host app for the engine, with pages: the anfs on this machine through partitia-anfs and
anfs-model (its toolkit API, the **read grant**), laid out as anfs's own ui is: choose an
organisation, then its Home, spaces, items, questions, documents and reports in a rail down the
left. partitia-ui's shell and tokens, RubyUI components. It was the testbed's `anfs-console`
(cnfs-ctgh). The engine itself stays headless: what the pages need is in its Gemfile, never its
gemspec.

```sh
cd partitia/anfs/test/dummy
PORT=3961 bin/dev            # rails server + tailwindcss:watch; http://127.0.0.1:3961
```

From another device on the tailnet, without `tailscale serve`: listen on this machine's tailnet
address alone (never `0.0.0.0`: there is no sign-in, and anyone reaching it reads anfs's records).

```sh
BINDING=$(tailscale ip -4) ANFS_CONSOLE_OPEN=1 ANFS_CONSOLE_HOSTS=<machine>.<tailnet>.ts.net PORT=3961 bin/dev
```

Needs anfsd running (its toolkit API on 127.0.0.1:47100, the token file
`~/.local/state/anfs/rpc/token.read`, both found by anfs-sdk). No pcm services.

## Pages

Paths are anfs's ui's (anfs-r569a): `/<org>/<space path>/<resource>`; a resource's name ends the
space path (`Place`).

| Page | Path | From anfs |
|---|---|---|
| Organisations | `/organizations` (`/` goes to the last one, a cookie) | `Anfs::Space.all` (wsm list), grouped by the first segment |
| New organisation | `/new` | `wsm.space.create`, committed: disabled under read |
| Home | `/anfs`, `/anfs/marketing` | the space, its sub-spaces; panels (lazy Turbo Frames): waiting items, open questions, latest reports |
| Spaces | `/anfs/spaces`; every one: `/admin/spaces` | `Anfs::Space.all` |
| Items | `/anfs/items` (`?needs[]=person`: Waiting on you) | `Anfs::Model::Dsm::Item.where` (dsm item list): filters state, kind, unit, waiting on; search; sortable; 50 a page |
| An item | `/anfs/items/<id>` | `Anfs::Model::Dsm::Item.find` (dsm item show): the body as Markdown, its questions (answer forms), its state (disabled under read) |
| Questions | `/anfs/questions` (`?state=answered`...) | `Question.where` (dsm question; the app's own model) |
| Documents | `/anfs/documents` (`?kind[]=adr`: Decisions), `/anfs/documents/<path>` | `Document.where`, `.find` (dsm document, show; the app's own model) |
| Reports | `/anfs/reports`, `/anfs/reports/<path>` | `Document`s of type report |
| Help | `/help` | |

States: a space with no docs store (`/cnfs/partitia/items`) shows what anfs said; anfs not
answering is a 503 page (`Anfs::SDK::ConnectionError`), a missing record a 404, a write under
read a 403 (a POST: the flash). Home's panels show a skeleton while they load, and their own
error.

## The look

partitia-ui's `Shell` (subclassed: `Components::Shell`) on RubyUI's `Sidebar` (collapses to its
icons, a `Sheet` on a phone); the rail's entries are partitia-support's navigation registry's
(`config/initializers/partitia_ui.rb`), the top bar's too. RubyUI: DropdownMenu (the
organisation picker), Badge, Card, Table, Breadcrumb, Empty, Skeleton, Alert, Button, Link,
Input, Textarea, Pagination, Separator, ThemeToggle. One status language (`Components::Status`:
each state an icon and a word, never colour alone). Tokens: fudge's (shadcn neutral), with
`--warning` and `--success` darkened so their words read at 4.5:1. Markdown: commonmarker (raw
HTML not passed through), Tailwind's typography plugin on the tokens (`prose-anfs`).

## Tests

With the engine's (`bin/rails test 'test/**/*_test.rb'`, or `rake test`, from `anfs/`): the pages
in `test/system` (Capybara's rack_test driver, no browser) over a small anfs of their own
(`test/support/fake_anfs.rb`), the write paths there only, under the write grant;
`test/live/smoke_test.rb` reads every page from this machine's anfs (`ANFS_LIVE=0` skips it).

## Decisions

1. **No sign-in**: `ApplicationController#local_only` answers this machine only, unless
   `ANFS_CONSOLE_OPEN=1`.
2. **Lists filtered in memory** (`RecordList`), not partitia-ui's `List`/`ListTable` (which are
   ActiveRecord relations): anfs's lists are read whole; facet counts as anfs's.
3. **A 20-second in-process cache** (`ReadCache`) of the lists: the rail's counts read them on
   every page.
4. **Writes**: answering a question, setting an item's state and making an organisation are
   tested on the fake under write, and shown disabled under read.
5. **The look follows anfs-ui-kit later**, once anfs's own ui has settled (cnfs-ctgh).
