require "partitia/ui/version"
require "partitia/ui/engine"
require "partitia/ui/host_fields"
require "pagy"

# The host's RubyUI kit (ARCHITECTURE Q4: a top-level namespace the library expects).
# The components themselves are the app's (app/components/ruby_ui, copied there by
# `ruby_ui:component` through partitia:ui:install); the host's
# config/initializers/ruby_ui.rb makes that directory this namespace. Defined here too
# so partitia-ui's classes load in an app that has not run the installer yet.
module RubyUI
  extend Phlex::Kit
end

module Partitia
  # partitia's UI (ADR 0008): operator screens over the headless core's services, their
  # thin controllers, and the default shell (Partitia::Ui::Shell). Phlex + RubyUI.
  #
  # The shell reads everything app-specific through the seams below, so it depends on no
  # other partitia gem. Each is a callable taking the Rails view context (the `view`
  # navigation items get), set from config/initializers/partitia_ui.rb. current_user,
  # sign_in_path and user_label default to partitia-support's actor seams
  # (Partitia::Support.current_actor, .sign_in_path, .actor_label), which the app sets once
  # for the shell and every engine; set them here only for the shell to differ:
  #
  #   Partitia::Ui.current_user  = ->(view) { Partitia::Iam::Current.user }
  #   Partitia::Ui.sign_in_path  = ->(view) { view.partitia_cognito.login_path }
  #   Partitia::Ui.sign_out_path = ->(view) { view.partitia_cognito.logout_path }
  #   Partitia::Ui.context       = ->(view) { :default }  # :default, :tenant or :platform
  #   Partitia::Ui.user_label    = ->(user) { user.email }
  module Ui
    # Screens: app/views/partitia/ui/<resource>/<action>.rb is
    # Partitia::Ui::Views::<Resource>::<Action> (the engine makes that directory this
    # namespace, mirroring Phlex's Views:: in the app).
    module Views
    end

    # Where the shell is drawn, for the navigation registry: :tenant on a tenant's
    # subdomain, :platform on the apex of a multi-tenant app (the platform console, and
    # the reserved platform database), :default without partitia-tenanted.
    DEFAULT_CONTEXT = lambda do |_view|
      next :default unless defined?(Partitia::Tenanted) && defined?(::ApplicationRecord) &&
                           ::ApplicationRecord.respond_to?(:current_tenant)

      handle = ::ApplicationRecord.current_tenant
      handle.blank? || handle.to_s == Partitia::Tenanted::RESERVED_HANDLE ? :platform : :tenant
    end

    # The request's actor (partitia-support's seam: the controller's current_user unless the
    # app sets Partitia::Support.current_actor)
    DEFAULT_CURRENT_USER = ->(view) { Partitia::Support.actor_for(view) }

    SEAMS = %i[context current_user user_label sign_in_path sign_out_path].freeze

    class << self
      # Callables (view) -> a path, or nil for none: the shell's sign-in link (signed
      # out) and sign-out button (signed in). Unset, the shell shows neither (sign_in_path:
      # unless the app set Partitia::Support.sign_in_path).
      attr_reader :sign_out_path

      def sign_in_path = @sign_in_path || Partitia::Support.sign_in_path

      SEAMS.each do |seam|
        define_method(:"#{seam}=") do |callable|
          raise ArgumentError, "Partitia::Ui.#{seam} must respond to #call" unless callable.nil? || callable.respond_to?(:call)

          instance_variable_set(:"@#{seam}", callable)
        end
      end

      def context = @context || DEFAULT_CONTEXT
      def current_user = @current_user || DEFAULT_CURRENT_USER
      def user_label = @user_label || Partitia::Support.actor_label

      # Every seam back to its default (specs).
      def reset!
        SEAMS.each { |seam| instance_variable_set(:"@#{seam}", nil) }
      end
    end
  end
end
