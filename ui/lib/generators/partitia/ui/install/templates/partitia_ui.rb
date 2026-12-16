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
# Unset: neither is shown. With partitia-cognito mounted at /auth:
# Partitia::Ui.sign_in_path  = ->(view) { view.partitia_cognito.login_path }
# Partitia::Ui.sign_out_path = ->(view) { view.partitia_cognito.logout_path }

# Which navigation context the shell draws: :default, :tenant or :platform. Default:
# :tenant on a tenant's subdomain and :platform on the apex with partitia-tenanted,
# :default without it.
# Partitia::Ui.context = ->(view) { :default }

# Your own menu items (partitia-support's registry; engines add theirs):
# Partitia::Support.navigation.add(:main, :reports, context: %i[default tenant],
#   label: "navigation.reports", path: ->(view) { view.main_app.reports_path }, icon: "list", order: 50)
