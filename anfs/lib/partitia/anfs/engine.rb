require "partitia/support"

module Partitia
  module Anfs
    # A headless engine (ARCHITECTURE §8): models over the toolkit API, no routes, views or
    # tables. Its models are app/models/partitia/anfs.
    class Engine < ::Rails::Engine
      isolate_namespace Partitia::Anfs
      include Partitia::Support::Engine

      # As ActiveRecord::RecordNotFound is a 404: what a controller lets through
      config.action_dispatch.rescue_responses.merge!(
        "Partitia::Anfs::NotFound" => :not_found,
        "Partitia::Anfs::Refused" => :forbidden,
        "Partitia::Anfs::Unreachable" => :service_unavailable
      )

      # A config change in development takes effect on reload: the next call builds the client again
      config.to_prepare { Partitia::Anfs.reset! unless Partitia::Anfs.transport }
    end
  end
end
