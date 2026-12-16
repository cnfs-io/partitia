Rails.application.routes.draw do
  mount Partitia::Ui::Engine => "/console" # where partitia:ui:install mounts it
  mount Lookbook::Engine => "/lookbook" if defined?(Lookbook) # development group only
end
