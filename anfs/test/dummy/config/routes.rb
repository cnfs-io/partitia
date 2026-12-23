Rails.application.routes.draw do
  mount Partitia::Anfs::Engine => "/partitia-anfs"
end
