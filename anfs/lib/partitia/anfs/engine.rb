require "partitia/support"

module Partitia
  module Anfs
    # A headless engine (ARCHITECTURE §8): no models of its own (anfs-model's are anfs's), no
    # routes, views or tables. What a controller lets through of theirs answers its HTTP status.
    class Engine < ::Rails::Engine
      isolate_namespace Partitia::Anfs
      include Partitia::Support::Engine

      config.action_dispatch.rescue_responses.merge!(RESCUE_RESPONSES)

      # A config change in development takes effect on reload: the next call builds the client again
      config.to_prepare { Partitia::Anfs.reset! unless Partitia::Anfs.transport }
    end
  end
end
