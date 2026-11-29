module Partitia
  module Ui
    # The default shell (ADR 0008 §4): the inside of the app's <body>. A top bar (the
    # brand, the :main navigation for the current context, the user menu), the flash, and
    # the page in the content slot. The app's layout renders it:
    #
    #   # app/views/layouts/application.rb (Phlex)
    #   body { render Partitia::Ui::Shell.new(brand: "Acme") { yield } }
    #
    #   <%# app/views/layouts/application.html.erb %>
    #   <body><%= render Partitia::Ui::Shell.new(brand: "Acme") do %><%= yield %><% end %></body>
    #
    # Everything app-specific comes from the navigation registry (support) and the
    # Partitia::Ui seams (context, current_user, user_label, sign_in_path,
    # sign_out_path), so the shell depends on no other partitia gem. To change it,
    # pass options, subclass it and override a part (#brand, #top_bar, #user_menu,
    # #flash_messages, #content), or write your own layout over the same registry.
    class Shell < Component
      FLASH_VARIANTS = { "alert" => :destructive, "error" => :destructive, "notice" => nil }.freeze

      # brand: the app's name (a String) or a component to render in its place.
      # home: where the brand links (a path, or a callable taking the view); default
      # the first :main item of the context, else "/".
      # context: the navigation context; default Partitia::Ui.context.
      def initialize(brand: nil, home: nil, context: nil)
        @brand = brand
        @home = home
        @context = context
      end

      def view_template(&page)
        div(class: "flex min-h-screen flex-col bg-background text-foreground") do
          top_bar
          main(class: "mx-auto w-full max-w-6xl flex-1 px-4 py-8 sm:px-6") do
            flash_messages
            content(&page)
          end
        end
      end

      private

      # On a phone the main nav wraps to a row of its own, scrolling sideways, under the brand
      # and the user menu; from sm up it is one row
      def top_bar
        header(class: "sticky top-0 z-40 border-b border-border bg-background/95 backdrop-blur") do
          div(class: "mx-auto flex w-full max-w-6xl flex-wrap items-center gap-x-6 gap-y-1 px-4 py-2 sm:h-14 sm:flex-nowrap sm:px-6 sm:py-0") do
            brand
            main_nav
            div(class: "ml-auto flex items-center gap-3") { user_menu }
          end
        end
      end

      def brand
        a(href: home_path, class: "flex items-center gap-2 font-semibold tracking-tight", data: { shell: "brand" }) do
          if @brand.is_a?(Phlex::SGML)
            render @brand
          else
            span(class: "inline-flex size-7 items-center justify-center rounded-md bg-primary text-xs font-bold text-primary-foreground") do
              brand_name.first.to_s.upcase
            end
            span { brand_name }
          end
        end
      end

      def main_nav
        items = nav_items(:main)
        return if items.empty?

        nav(class: "order-last -mx-3 flex w-[calc(100%+1.5rem)] items-center gap-1 overflow-x-auto text-sm sm:order-none sm:mx-0 sm:w-auto sm:overflow-visible",
            aria_label: "Main") do
          items.each { |item| nav_link(item) }
        end
      end

      def nav_link(item)
        path = item.path_for(view)
        active = current?(path)
        a(href: path,
          class: [ "inline-flex shrink-0 items-center gap-2 whitespace-nowrap rounded-md px-3 py-1.5 transition-colors",
                   active ? "bg-muted font-medium text-foreground" : "text-muted-foreground hover:bg-muted/60 hover:text-foreground" ],
          aria_current: (active ? "page" : nil),
          data: { shell_nav: item.id }) do
          render Icon.new(item.icon) if item.icon
          span { label_for(item) }
        end
      end

      # The signed-in principal's name, the :user items, sign out; or sign in.
      def user_menu
        user = current_user
        if user
          nav_items(:user).each do |item|
            a(href: item.path_for(view), class: "whitespace-nowrap text-sm text-muted-foreground hover:text-foreground", data: { shell_nav: item.id }) { label_for(item) }
          end
          div(class: "flex items-center gap-2", data: { shell: "user" }) do
            span(class: "inline-flex size-8 items-center justify-center rounded-full bg-muted text-xs font-semibold text-muted-foreground") { initials(user_label(user)) }
            span(class: "hidden text-sm font-medium sm:inline") { user_label(user) }
          end
          sign_out
        elsif (path = seam_path(:sign_in_path))
          # No Turbo: the sign-in redirects to the IdP, another origin
          Link(href: path, variant: :outline, size: :sm, data: { turbo: "false", shell: "sign-in" }) do
            render Icon.new("log-in")
            span(class: "ml-2") { t("partitia_ui.shell.sign_in") }
          end
        end
      end

      def sign_out
        path = seam_path(:sign_out_path)
        return unless path

        label = t("partitia_ui.shell.sign_out")
        form_for_action(action: path, method: :delete, data: { turbo: "false" }) do
          # On a phone, the icon alone; its name stays for screen readers and the tooltip
          Button(type: :submit, variant: :ghost, size: :sm, aria_label: label, title: label, data: { shell: "sign-out" }) do
            render Icon.new("log-out")
            span(class: "ml-2 hidden sm:inline") { label }
          end
        end
      end

      # flash[:notice] and flash[:alert] (others too), each an Alert whose text carries
      # id="<key>" (cnfs smoke reads id="alert" on a refused sign-in).
      def flash_messages
        messages = flash.to_hash.select { |_key, message| message.is_a?(String) && message.present? }
        return if messages.empty?

        div(class: "mb-6 space-y-3") do
          messages.each do |key, message|
            Alert(variant: FLASH_VARIANTS.fetch(key.to_s, nil), role: (key.to_s == "notice" ? "status" : "alert")) do
              AlertDescription { p(id: key.to_s) { message } }
            end
          end
        end
      end

      # The page. render(block) outputs what the block returns when it wrote nothing (a
      # layout's yield returns the page as a String), after the flash wrote its part.
      def content(&block)
        render(block) if block
      end

      def nav_items(section)
        Partitia::Support.navigation.items(section, context: nav_context, view: view)
      end

      def nav_context = @nav_context ||= (@context || Partitia::Ui.context.call(view))&.to_sym || :default

      def current_user = Partitia::Ui.current_user.call(view)

      def user_label(user) = Partitia::Ui.user_label.call(user).to_s

      def seam_path(seam) = Partitia::Ui.public_send(seam)&.call(view)

      def label_for(item) = t(item.label, default: item.label.to_s.split(".").last.humanize)

      def brand_name
        (@brand.presence || ::Rails.application.class.module_parent_name.titleize).to_s
      end

      def home_path
        return @home.respond_to?(:call) ? @home.call(view) : @home if @home

        nav_items(:main).first&.path_for(view) || "/"
      end

      def current?(path)
        here = request.path
        here == path || (path != "/" && here.start_with?("#{path.chomp('/')}/"))
      end

      def initials(label)
        words = label.split(/[\s@._-]+/).reject(&:empty?)
        (words.size > 1 ? words.first(2).map { |w| w[0] } : [ label[0, 2] ]).join.upcase
      end
    end
  end
end
