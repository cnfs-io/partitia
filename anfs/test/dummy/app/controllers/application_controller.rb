class ApplicationController < ActionController::Base
  # The app's layout (cnfs new): app/views/layouts/application.rb, partitia-ui's shell
  layout -> { Views::Layouts::Application }

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  # anfs's records, read with the machine's read token: this machine's requests only, unless
  # ANFS_CONSOLE_OPEN=1 (there is no sign-in in this app)
  before_action :local_only

  # What anfs's SDK and models raise, as pages in the shell (the engine's statuses: 404, 403, 503)
  rescue_from(*Records::ERRORS, with: :anfs_failed)
  rescue_from Anfs::Model::RecordNotFound, with: :not_found
  rescue_from Anfs::SDK::ConnectionError, with: :unreachable
  rescue_from Anfs::SDK::Refused, with: :refused

  helper_method :current_place, :current_organization, :organizations, :rail_counts, :anfs_writable?

  private

  def local_only
    return if request.local? || ENV["ANFS_CONSOLE_OPEN"] == "1"

    render plain: "anfs console answers this machine only (ANFS_CONSOLE_OPEN=1 opens it)", status: :forbidden
  end

  # The place the page is in (Place), nil outside an organisation
  def current_place = nil

  def current_organization = nil

  # The rail's counts ({waiting:, questions:}), none outside an organisation
  def rail_counts = {}

  # Every organisation, for the picker; none when anfs does not answer (the page says why)
  def organizations
    @organizations ||= Organization.all
  rescue *Records::ERRORS
    @organizations = []
  end

  def anfs_writable? = Partitia::Anfs.write?

  def not_found(error)
    render Views::Errors::Show.new(kind: :not_found, message: error.message), status: :not_found
  end

  def unreachable(error)
    render Views::Errors::Show.new(kind: :unreachable, message: error.message), status: :service_unavailable
  end

  def refused(error)
    if request.post?
      redirect_back_or_to(root_path, alert: error.message, status: :see_other)
    else
      render Views::Errors::Show.new(kind: :refused, message: error.message), status: :forbidden
    end
  end

  def anfs_failed(error)
    render Views::Errors::Show.new(kind: :failed, message: error.message), status: :bad_gateway
  end
end
