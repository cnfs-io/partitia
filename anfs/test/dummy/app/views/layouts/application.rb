# The app's layout (cnfs new): its <head>, and the shell as the <body> (ADR 0008 §4): the app's
# Components::Shell, partitia-ui's laid out as anfs's ui is (the rail, the top bar with the
# organisation picker and the registry's items), the flash, the page. ApplicationController uses
# it (layout -> { Views::Layouts::Application }).
class Views::Layouts::Application < Phlex::HTML
  include Phlex::Rails::Layout
  include Phlex::Rails::Helpers::ContentFor

  BRAND = "anfs console"

  # The theme before the first paint: localStorage.theme (RubyUI's ThemeToggle keeps it), else
  # the system's (prefers-color-scheme)
  THEME = <<~JS.freeze
    (function(){var d=document.documentElement;try{var t=localStorage.theme;if(t==="dark"||(!t&&matchMedia("(prefers-color-scheme: dark)").matches))d.classList.add("dark")}catch(e){}})();
  JS

  def view_template
    doctype
    html(lang: "en") do
      head do
        title { [ content_for(:title), BRAND ].compact.join(" · ") }
        script { raw safe(THEME) }
        meta(name: "viewport", content: "width=device-width,initial-scale=1")
        meta(name: "apple-mobile-web-app-capable", content: "yes")
        meta(name: "application-name", content: BRAND)
        meta(name: "mobile-web-app-capable", content: "yes")
        csrf_meta_tags
        csp_meta_tag
        yield(:head)
        link(rel: "icon", href: "/icon.png", type: "image/png")
        link(rel: "icon", href: "/icon.svg", type: "image/svg+xml")
        link(rel: "apple-touch-icon", href: "/icon.png")
        stylesheet_link_tag :app, "data-turbo-track": "reload"
        javascript_importmap_tags
      end
      body do
        render Components::Shell.new(brand: BRAND) { yield }
      end
    end
  end
end
