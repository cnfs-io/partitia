# A stand-in for a platform console screen (partitia-ui's tenant console is the
# real one, ADR 0008): it runs Partitia::Tenanted.platform_console_guard as a
# before_action, as every console controller does, so the guard seam is proven
# here without any screens.
class PlatformConsoleController < ApplicationController
  before_action { instance_exec(&Partitia::Tenanted.platform_console_guard) }

  def show
    render plain: "platform console: #{Partitia::Tenanted::Tenant.count} tenants"
  end
end
