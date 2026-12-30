# frozen_string_literal: true

# The tailnet: `tailscale serve` proxies https://<machine>.<tailnet>.ts.net:<port> to 127.0.0.1, so
# Rails sees that host name. ANFS_CONSOLE_HOSTS (comma-separated, e.g.
# roberts-macbook-pro.beardie-kardashev.ts.net) lets those names through host authorization. The
# proxy forwards the visitor's address, so the console also needs ANFS_CONSOLE_OPEN=1 there: the
# serve is tailnet-only, and the app has no sign-in.
ENV.fetch("ANFS_CONSOLE_HOSTS", "").split(",").map(&:strip).reject(&:empty?).each do |host|
  Rails.application.config.hosts << host
end
