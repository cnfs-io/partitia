# partitia-ui configuration: the shell's seams (Partitia::Ui::Shell, partitia-ui's README).
#
# The shell (your layout renders it) reads everything app-specific from here and from
# partitia-support's navigation registry, so it depends on no other partitia gem. Each
# seam is a callable given the view (the Rails view context).

# Who is signed in, the name the user menu shows and the sign-in link are partitia-support's
# actor seams, set once for the shell and every engine (Partitia::Support.current_actor,
# .actor_label, .sign_in_path; default: the controller's current_user, its name else email,
# no link). Set these only for the shell to differ.
# Partitia::Ui.current_user = ->(view) { Partitia::Iam::Current.user }
# Partitia::Ui.user_label = ->(user) { user.email }

# The user menu's sign-in link (signed out) and sign-out button (signed in, a DELETE).
# Unset: neither is shown. With partitia-signin mounted at /auth:
# Partitia::Ui.sign_in_path  = ->(view) { view.partitia_signin.login_path }
# Partitia::Ui.sign_out_path = ->(view) { view.partitia_signin.logout_path }

# Which navigation context the shell draws: :default, :tenant or :platform. Default:
# :tenant on a tenant's subdomain and :platform on the apex with partitia-tenanted,
# :default without it.
# Partitia::Ui.context = ->(view) { :default }

# Your own menu items (partitia-support's registry; engines add theirs):
# Partitia::Support.navigation.add(:main, :reports, context: %i[default tenant],
#   label: "navigation.reports", path: ->(view) { view.main_app.reports_path }, icon: "list", order: 50)

# anfs console: the top bar's items (:main) and the rail's (Components::Rail). The rail's sections
# are :rail_home, :rail_work (labelled with the organisation, as anfs's ui labels its Work
# section) and :rail_foot; an entry's children are the section :"rail.<id>". Their paths are the
# current place's (view.current_place: /anfs/marketing/items in anfs/marketing); counts come from
# view.rail_counts by the item's id.
Partitia::Support.navigation.add(:main, :organizations, label: "navigation.organizations", path: "/organizations",
                                 icon: "building", order: 10)
Partitia::Support.navigation.add(:main, :all_spaces, label: "navigation.all_spaces", path: "/admin/spaces",
                                 icon: "layers", order: 20)

in_org = ->(view) { view.current_place.present? }
at = ->(resource, query = nil) { ->(view) { [ view.current_place.path(resource), query ].compact.join("?") } }

Partitia::Support.navigation.add(:rail_home, :home, label: "navigation.home", icon: "home", order: 10,
                                 path: ->(view) { view.current_place.path }, visible_if: in_org)
Partitia::Support.navigation.add(:rail_work, :spaces, label: "navigation.spaces", icon: "spaces", order: 10,
                                 path: at.call("spaces"), visible_if: in_org)
Partitia::Support.navigation.add(:rail_work, :items, label: "navigation.items", icon: "items", order: 20,
                                 path: at.call("items"), visible_if: in_org)
Partitia::Support.navigation.add(:"rail.items", :waiting, label: "navigation.waiting", icon: "inbox", order: 10,
                                 path: at.call("items", "needs%5B%5D=person"), visible_if: in_org)
Partitia::Support.navigation.add(:"rail.items", :questions, label: "navigation.questions", icon: "help-circle", order: 20,
                                 path: at.call("questions"), visible_if: in_org)
Partitia::Support.navigation.add(:rail_work, :documents, label: "navigation.documents", icon: "docs", order: 30,
                                 path: at.call("documents"), visible_if: in_org)
Partitia::Support.navigation.add(:"rail.documents", :decisions, label: "navigation.decisions", icon: "scale", order: 10,
                                 path: at.call("documents", "kind%5B%5D=adr"), visible_if: in_org)
Partitia::Support.navigation.add(:rail_work, :reports, label: "navigation.reports", icon: "reports", order: 40,
                                 path: at.call("reports"), visible_if: in_org)
Partitia::Support.navigation.add(:rail_foot, :help, label: "navigation.help", icon: "help", order: 10, path: "/help")
