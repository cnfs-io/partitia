# Partitia::Ui

partitia's UI (ADR 0008): the operator screens over the headless core gems' services, their
thin controllers and routes, and the default shell. Phlex and RubyUI. An app that doesn't
install it mounts no screens.

partitia-ui ships no layout, no JavaScript and no Tailwind build: its screens render in the
app's layout (usually the shell), the app's Tailwind compiles its classes, and the RubyUI
components it uses, and their Stimulus controllers and its own, are the app's own source
(the installer writes them).

## Install

```bash
bundle add partitia-ui            # cnfs new does this when the recipe has `ui`
bin/rails generate partitia:ui:install
```

`cnfs new` (a recipe with `ui`) also adds tailwindcss-rails and runs `tailwindcss:install`
first, and writes the app's layout on the shell. By hand, an app without Tailwind runs
`bundle add tailwindcss-rails && bin/rails tailwindcss:install` first (the installer says
so otherwise).

The installer is idempotent (a second run changes nothing; a file it wrote once is the app's
and is never replaced) and ends by printing what is left. It:

| Step | Writes |
|---|---|
| Mounts the engine | `mount Partitia::Ui::Engine => "/console"` in `config/routes.rb` |
| Phlex (fudge's setup) | `config/initializers/phlex.rb` (`Views::*` in `app/views`, `Components::*` in `app/components`: top-level, ARCHITECTURE Q4), `app/components/base.rb` (`Components::Base`), `app/views/base.rb` (`Views::Base`) |
| RubyUI | `config/initializers/ruby_ui.rb` (as `ruby_ui:install` writes it), `app/components/ruby_ui/base.rb` |
| RubyUI components | Alert, Badge, Button, Card, DataTable, Form, Input, Link, NativeSelect, Table, Typography into `app/components/ruby_ui/<name>/`, through RubyUI's own generator (`ruby_ui:component`), only those missing. That generator also brings their dependencies (DataTable's Checkbox, DropdownMenu, Pagination), writes their Stimulus controllers into `app/javascript/controllers/ruby_ui/` and pins their packages (`bin/importmap pin @floating-ui/dom` for DropdownMenu). More: `bin/rails generate ruby_ui:component <Name>` |
| Stimulus controllers | partitia-ui's own, from its templates, into `app/javascript/controllers/partitia_ui/` (identifier `partitia-ui--<name>`): `list_filters_controller.js`. Importmap's `eagerLoadControllersFrom` finds them; a bundler app gets `stimulus:manifest:update`. Not without Stimulus (`app/javascript/controllers/application.js`): the installer says so |
| The shell's seams | `config/initializers/partitia_ui.rb`, commented |
| Tailwind sources | `@import "../builds/tailwind/partitia_ui";` in `app/assets/tailwind/application.css` (below) |
| Design tokens | the token block, appended to the same file, unless it defines `--primary` already |

Front end: the gemspec depends on phlex-rails, ruby_ui (for its generator), tailwind_merge
(which RubyUI's components require) and pagy (lists' pages). Not on turbo, stimulus, importmap
or Tailwind: the app's choices stay the app's. Everything partitia-ui renders works without
JavaScript; with Turbo and the controllers the installer writes, lists filter and search in
place (below). Its forms are plain HTML forms (the token, `_method`), so they work with Turbo
Drive (a failed save answers 422) and without it; links and buttons that leave for the IdP
(sign in, sign out) carry `data-turbo="false"`.

An app that installed partitia-ui before DataTable: run the installer again (it adds only
what is missing), restart the server and rebuild Tailwind.

### Tailwind sources

The app owns its Tailwind (tailwindcss-rails 4, Tailwind v4). partitia-ui's classes reach it
through tailwindcss-rails' engines support: the gem has
`app/assets/tailwind/partitia_ui/engine.css` (its `@source` lines, relative to that file);
every `tailwindcss:build` and `tailwindcss:watch` writes
`app/assets/builds/tailwind/partitia_ui.css` in the app (gitignored, it holds this machine's
gem path), which the app's `application.css` imports. The app's own `app/components` (the
RubyUI sources) and `app/views` are found by Tailwind's automatic source detection.

With cssbundling-rails instead (`app/assets/stylesheets/application.tailwind.css`) the
installer adds the tokens and prints the two `@source` lines to add by hand.

## The shell

`Partitia::Ui::Shell` is the inside of the app's `<body>`: a top bar (brand, the `:main`
navigation for the current context, the user menu), the flash, and the page.

```ruby
# app/views/layouts/application.rb (cnfs new's Phlex layout)
class Views::Layouts::Application < Views::Base
  include Phlex::Rails::Layout

  def view_template
    doctype
    html do
      head { ... }
      body { render Partitia::Ui::Shell.new(brand: "Acme") { yield } }
    end
  end
end
# ApplicationController: layout -> { Views::Layouts::Application }
```

```erb
<%# app/views/layouts/application.html.erb (an ERB layout) %>
<body>
  <%= render Partitia::Ui::Shell.new(brand: "Acme") do %>
    <%= yield %>
  <% end %>
</body>
```

Options: `brand:` (a String, or a Phlex component rendered in its place), `home:` (where
the brand links: a path or a callable taking the view; default the context's first `:main`
item, else `/`), `context:` (default `Partitia::Ui.context`). To change more, subclass it and
override a part (`brand`, `top_bar`, `main_nav`, `user_menu`, `flash_messages`, `content`),
or write your own layout over the same registry and seams.

What it renders, from where:

| Part | From |
|---|---|
| Main navigation | `Partitia::Support.navigation.items(:main, context:, view:)`: visible items, sorted; the current one gets `aria-current="page"`. Labels are i18n keys (humanized when untranslated); icons are names `Partitia::Ui::Icon` knows |
| User menu | `Partitia::Ui.current_user` (a principal, or nil); labelled by `Partitia::Ui.user_label`; then the `:user` items, and a sign-out button (`DELETE Partitia::Ui.sign_out_path`). Signed out: a sign-in link (`Partitia::Ui.sign_in_path`) |
| Flash | every String in `flash`, as a RubyUI Alert (`alert`/`error` destructive); the message's element has `id="<key>"` (`#notice`, `#alert`: `cnfs smoke --login` reads `#alert`) |
| Content | the block: the page |

### Seams

The shell depends on no other partitia gem. It reads the app through callables, each given
the view (the Rails view context), set in `config/initializers/partitia_ui.rb`:

| Seam | Default | cnfs new wires |
|---|---|---|
| `Partitia::Ui.context` | `:tenant` on a tenant's subdomain, `:platform` on the apex (and the reserved platform database) with partitia-tenanted; `:default` without it | the default |
| `Partitia::Ui.current_user` | `view.current_user` when the controller exposes it (`Partitia::Iam::Authenticatable`'s `helper_method`) | `Partitia::Iam::Current.user` |
| `Partitia::Ui.user_label` | `name`, else `email`, else `to_s` | the default |
| `Partitia::Ui.sign_in_path` | none (no link) | `view.partitia_cognito.login_path` (not on a multi-tenant app's apex, where sign-in is a 404) |
| `Partitia::Ui.sign_out_path` | none (no button) | `view.partitia_cognito.logout_path` |

Navigation contexts: `:default` (an app without tenancy), `:tenant` (a tenant's subdomain),
`:platform` (the platform console, on the apex). Sections the shell reads: `:main`, `:user`.

## Building screens (partitia-ui's, and an engine's on it)

- A screen is a Phlex view under `app/views/partitia/ui/<resource>/<action>.rb`, class
  `Partitia::Ui::Views::<Resource>::<Action> < Partitia::Ui::View` (the engine makes that
  directory the `Partitia::Ui::Views` namespace). The controller renders it:
  `render Views::Tenants::Index.new(tenants:)`, in the host's layout.
- Components subclass `Partitia::Ui::Component` (Phlex, the host's RubyUI kit, route and
  flash helpers, `form_for_action`). `Partitia::Ui::View` adds `page_title` (the layout's
  `<title>`) and `page_header`.
- No logic in components: the controller calls the core's services and passes plain values
  (the tenant console's controller computes each tenant's address, the view prints it).
- Style with the semantic tokens below (`bg-primary`, `text-muted-foreground`,
  `border-border`), never raw colours, so the app's values apply.
- Menu items: `Partitia::Support.navigation.add(section, id, context:, label:, path:, icon:,
  order:, visible_if:)` from an engine initializer.

### Host fields on an engine's screens

A host that adds a column (or a method) to an engine model (support's `extend_model`, D9)
shows it on that engine's screens without overriding a view. It declares the fields per
model, by name, in `config/initializers/partitia_ui.rb`:

```ruby
Partitia::Ui.host_fields "Appwork::Crm::Contact",
  show: [ :lgat_referral_source, { lgat_enrolled: ->(contact) { contact.enrolled? ? "Yes" : "No" } } ],
  form: [ :lgat_referral_source, { lgat_notes: :textarea } ]
```

- `show:` names (the value is `record.public_send(name)`), or `name => callable(record)`.
- `form:` names (a text input), or `name => type`: `text email tel url number date textarea`.
- Labels are the model's `human_attribute_name` (the host's i18n,
  `activerecord.attributes.appwork/crm/contact.lgat_referral_source`). A subclass (STI)
  gets its superclass's fields.

An engine screen on `Partitia::Ui::View` has two slots: `host_show_fields(record)` (`{ label
=> value }`, for its details) and `host_form_fields(record)` (`[Field(name, type)]`, drawn
with the screen's own inputs, after its own fields). Its controller permits
`Partitia::Ui::HostFields.permitted(Model)` alongside its own params. crm's show and form
screens are the first.

### Lists: filters, sort and pages

A list screen declares what may be filtered and sorted in a `Partitia::Ui::List` subclass;
the controller builds one from the request's params and the view draws it with
`Partitia::Ui::ListTable`, on RubyUI's DataTable. All state is in the query string, so a
filtered, sorted page of a list is a link.

```ruby
class LeadList < Partitia::Ui::List
  text :q, scope: :search, label: "leads.filters.q"          # ?q=ann (a named scope, or columns:)
  select :status, choices: -> { Lead.statuses.keys.map { [ it, it.humanize ] } },
                  otherwise: ->(rel) { rel.active }            # ?status=qualified; none: active
  owner :owner                                                 # ?owner=mine | none | <GlobalID>
  date_range :created, column: :created_at                     # ?created_from=…&created_to=…
  sort :name, :last_name, :first_name                          # ?sort=name&direction=desc
  sort :created, :created_at
  default_sort "-created"                                      # no sort param: newest first
  per_page 25                                                  # ?page=2 (the default)
end

list = LeadList.new(Lead.includes(:owner), params, user: current_user, owners: candidates)
list.results                                                   # filtered and ordered (a relation)
list.records                                                   # the current page of it
list.pagy                                                      # the Pagy::Offset
```

```ruby
render Partitia::Ui::ListTable.new(list: @list, id: "leads") do |table|
  TableHeader do
    TableRow do
      table.sort_head(:name, "Name")                           # DataTableSortHead; plain when not sortable
      TableHead { "Owner" }
    end
  end
  TableBody { @leads.each { |lead| TableRow { ... } } }
end
```

What `ListTable` draws, from where:

| Part | From |
|---|---|
| The frame | DataTable's markup (`turbo-frame` `<id>_list`, target `_top`, `ruby-ui--data-table`), plus `data-turbo-action="advance"` so the address bar follows the search and filters (DataTable takes no attributes for its frame) |
| Search | RubyUI's `DataTableSearch` for the list's first text filter: `ruby-ui--data-table-search` submits it into the frame 300 ms after typing stops, keeping focus; the other state rides along hidden |
| Filters | `Partitia::Ui::ListFilters`: the other filters as a GET form into the frame. `partitia-ui--list-filters` submits it when a select or date changes, keeps focus, leaves blank fields out of the URL, and hides the Apply button, which is there for no JavaScript (or no controller) |
| Headers | RubyUI's `DataTableSortHead`: `sort` and `direction` (asc, desc, then back to the list's default), filters kept, the page dropped; `aria-sort` on the column the list is sorted by, the default too |
| Pages | `1–25 of 132` (and `note:`, a total) and RubyUI's `DataTablePagination` over `list.pagy` (its pagy adapter), the state kept |

Sort and page links leave the frame (target `_top`): a whole-page Turbo visit, as DataTable has
it. Without Turbo or JavaScript every control is a plain GET.

- Only declared params are read, only String values, and a choice must be one of the
  filter's choices; sorts are by declared keys only, directions `asc` or `desc`, the page an
  integer clamped to the pages there are. No param reaches `where`, `order` or `offset` as SQL.
- Text filters are `LIKE` through Arel's case-insensitive match (ILIKE on Postgres), so any
  database Rails supports; `%` and `_` in the term are literal.
- Date ranges include both days, either end open; on a datetime column the days are the
  app's time zone's.
- The owner filter offers Mine (with a user), Unassigned and each of `owners`, labelled by
  `owner_label:` (default `Partitia::Ui.user_label`); an owner not offered is never looked up.
- `if:` (a callable) on a filter or sort leaves it out, params and all (a column an app's
  configuration does not have).
- Labels, placeholders and a select's `blank:` are i18n keys or Strings; partitia-ui's own
  words are under `partitia_ui.list`.
- Chosen over ransack: its form and sort helpers are ActionView (not Phlex), its URL names
  columns and predicates, and "mine" needs the current user it cannot see. Pages are pagy's
  (`Pagy::Offset`, built here rather than with pagy's controller helper, so the page param is
  read like the rest); RubyUI's adapter reads `page` and `pages` from it.

## Design tokens

Semantic CSS variables in shadcn's names (ADR 0008 §5). The values are the app's: the
installer appends fudge's (shadcn's neutral theme, light and `.dark`) to the app's
`application.css` once, between `/* partitia-ui: design tokens (begin) */` and `(end)`;
change them there. `@theme inline` maps each to Tailwind (`--color-<name>`, so `bg-primary`,
`text-muted-foreground`; `--radius-sm|md|lg|xl` from `--radius`). Dark mode is the `.dark`
class on an ancestor (`@custom-variant dark`).

| Token | Use |
|---|---|
| `--background`, `--foreground` | the page and its text |
| `--card`, `--card-foreground` | cards |
| `--popover`, `--popover-foreground` | menus, popovers |
| `--primary`, `--primary-foreground` | primary actions, the brand mark |
| `--secondary`, `--secondary-foreground` | secondary actions |
| `--muted`, `--muted-foreground` | quiet surfaces (the current nav item), secondary text |
| `--accent`, `--accent-foreground` | hover surfaces (ghost and outline buttons) |
| `--destructive`, `--destructive-foreground` | delete, errors, the alert flash |
| `--border` | borders (every element's default border colour) |
| `--input` | form control borders |
| `--ring` | focus rings |
| `--radius` | the corner radius the others derive from |
| `--warning`, `--warning-foreground`, `--success`, `--success-foreground` | RubyUI's alert and badge variants |
| `--chart-1` … `--chart-5` | charts |
| `--sidebar`, `--sidebar-foreground`, `--sidebar-primary`, `--sidebar-primary-foreground`, `--sidebar-accent`, `--sidebar-accent-foreground`, `--sidebar-border`, `--sidebar-ring` | a sidebar layout (RubyUI's Sidebar) |

partitia-ui, appwork and the app all use these names; no layer depends on another's gem for
its looks.

## Tenant console (with partitia-tenanted)

`/console/tenants`: list, show, new, edit, delete over `Partitia::Tenanted::Tenant` (creating
one provisions its database; deleting one leaves the database). Drawn only when
partitia-tenanted is loaded. `Partitia::Ui::TenantsController` inherits the host's
`ApplicationController`, so it renders in the host's layout, and runs
`Partitia::Tenanted.platform_console_guard` first (403 until the app sets it).

It registers in partitia-support's navigation registry: section `:main`, context
`:platform`, id `:tenants`, label `partitia_ui.navigation.tenants`, icon `building`.

## Development

`test/dummy` is a multi-tenant ERB host whose layout renders the shell, with Turbo and Stimulus
(importmap); the installer has run in it (its `app/components/ruby_ui` is RubyUI's source,
excluded from RuboCop; `app/javascript/controllers/ruby_ui` and `partitia_ui` the controllers). Request tests
cover the console, `test/components` the shell (`bin/rails test`). `cd test/dummy && bin/rails
tailwindcss:build` before looking at it in a browser.

## License
The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
