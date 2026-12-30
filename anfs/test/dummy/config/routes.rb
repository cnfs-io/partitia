Rails.application.routes.draw do
  mount Partitia::Ui::Engine => "/console"

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  # / goes to the organisation the cookie remembers, else the picker (anfs's ui does the same)
  root "home#root"
  get "organizations" => "organizations#index", as: :organizations
  get "new" => "organizations#new", as: :new_organization
  post "new" => "organizations#create"
  # Outside any organisation: every space wsm knows (anfs's /admin)
  get "admin", to: redirect("/admin/spaces")
  get "admin/spaces" => "spaces#all", as: :all_spaces
  get "help" => "help#show", as: :help
  # Home's panels, each a lazy Turbo Frame (its skeleton while it loads)
  get "panels/:panel" => "panels#show", as: :panel, constraints: { panel: /waiting|questions|reports/ }

  # An organisation's pages: /<org>/<space path>/<resource>/<rest> (Place; anfs-r569a). Each route
  # matches the place its path reads as; the first segment is the organisation
  scope format: false do
    get "/:org(/*rest)", to: "spaces#index", constraints: PlaceRoute.new("spaces")
    get "/:org(/*rest)", to: "items#index", constraints: PlaceRoute.new("items")
    get "/:org(/*rest)", to: "items#show", constraints: PlaceRoute.new("items", ->(rest) { rest.size == 1 })
    post "/:org(/*rest)", to: "items#state", constraints: PlaceRoute.new("items", ->(rest) { rest.size == 2 && rest[1] == "state" })
    post "/:org(/*rest)", to: "questions#answer",
                          constraints: PlaceRoute.new("items", ->(rest) { rest.size == 4 && rest[1] == "questions" && rest[3] == "answer" })
    get "/:org(/*rest)", to: "questions#index", constraints: PlaceRoute.new("questions")
    get "/:org(/*rest)", to: "documents#index", constraints: PlaceRoute.new("documents")
    get "/:org(/*rest)", to: "documents#show", constraints: PlaceRoute.new("documents", ->(rest) { rest.any? })
    get "/:org(/*rest)", to: "reports#index", constraints: PlaceRoute.new("reports")
    get "/:org(/*rest)", to: "reports#show", constraints: PlaceRoute.new("reports", ->(rest) { rest.any? })
    get "/:org(/*rest)", to: "home#show", constraints: PlaceRoute.new(nil)
  end
end
