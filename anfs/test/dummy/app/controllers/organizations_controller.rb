# The organisation picker (every organisation wsm knows) and making one (wsm new: the write grant)
class OrganizationsController < ApplicationController
  def index
    render Views::Organizations::Index.new(organizations: Organization.all)
  end

  def new
    render Views::Organizations::New.new(writable: anfs_writable?)
  end

  # wsm new <name>, committed; refused before any request under the read grant
  def create
    name = params[:name].to_s.strip
    unless name.match?(/\A[a-z][a-z0-9-]{0,30}\z/)
      return render Views::Organizations::New.new(writable: anfs_writable?, name:, error: "A name is lowercase letters, digits and -, a letter first"),
                    status: :unprocessable_content
    end

    # The command itself, not Anfs::Space.create: the model has no commit option
    Partitia::Anfs.gateway.call("wsm.space.create", { "space" => name, "commit" => true, "yes" => true })
    ReadCache.clear
    redirect_to "/#{name}", notice: "Made #{name}", status: :see_other
  end
end
