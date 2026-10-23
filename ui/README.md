# Partitia::Ui
partitia's UI (ADR 0008): the operator screens over the headless core gems'
services, their thin controllers and routes, and (D9) the default shell. An app
that doesn't install it mounts no screens.

## Usage

```bash
bin/rails generate partitia:ui:install   # mounts the engine at /console (a stub until D9)
```

### Tenant console (with partitia-tenanted)

`/console/tenants`: CRUD over `Partitia::Tenanted::Tenant`, moved from
partitia-tenanted as it was (ERB views; D9 makes them Phlex). Drawn only when
partitia-tenanted is loaded. `Partitia::Ui::TenantsController` inherits the host's
`ApplicationController`, so it renders in the host's layout, and runs
`Partitia::Tenanted.platform_console_guard` first (403 until the app sets it).

It registers in partitia-support's navigation registry: section `:main`, context
`:platform`, id `:tenants`, label `partitia_ui.navigation.tenants`, icon `building`.

## Installation
Add this line to your application's Gemfile:

```ruby
gem "partitia-ui"
```

And then execute:
```bash
$ bundle
```

Or install it yourself as:
```bash
$ gem install partitia-ui
```

## Contributing
Contribution directions go here.

## License
The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
