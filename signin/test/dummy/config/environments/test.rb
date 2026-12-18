Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = ENV["CI"].present?
  config.public_file_server.enabled = true
  config.consider_all_requests_local = true
  config.action_controller.perform_caching = false
  # A real store, emptied before each test (test_helper's setup): the OIDC discovery/JWKS
  # cache and the sign_in rate limit both live in it.
  config.cache_store = :memory_store
  config.action_dispatch.show_exceptions = :none
  config.action_controller.allow_forgery_protection = false
  config.active_support.deprecation = :stderr
end
