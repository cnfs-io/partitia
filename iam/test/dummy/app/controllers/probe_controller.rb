# Exercises Partitia::Iam::Authenticatable for request specs. `sign_in` stands in for the
# broker writing the canonical id into the session after a successful
# resolution; `whoami` reports the resolved principal; `protected_area` is
# behind require_authentication.
class ProbeController < ApplicationController
  include Partitia::Iam::Authenticatable

  before_action :require_authentication, only: :protected_area

  def whoami
    Rails.event.notify("iam.probe.whoami")
    render plain: current_user ? "user:#{current_user.id}" : "anonymous"
  end

  def protected_area
    render plain: "ok"
  end

  # Test-only session writer (the real writer is partitia-cognito's SessionsController):
  # the URN of the principal with that id.
  def sign_in
    session[Partitia::Iam.config.session_key] =
      Partitia::Iam::Urn.build(account: Partitia::Iam.current_account_handle, resource_type: "user", resource_id: params[:id])
    head :ok
  end
end
