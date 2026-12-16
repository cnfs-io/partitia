module Partitia
  module Dev
    # Only define the Railtie when Rails is present. This gem is a general
    # support library that may be required outside a Rails process (plain Ruby
    # scripts, non-Rails rake tasks, specs that don't boot Rails), where
    # ::Rails::Railtie would be an uninitialized constant.
    if defined?(Rails::Railtie)
      class Railtie < ::Rails::Railtie
        # partitia:dev:schema, :scratch, :reset (a Railtie's tasks are not loaded by themselves,
        # as an Engine's lib/tasks are)
        rake_tasks do
          load File.expand_path("../../tasks/partitia_dev_tasks.rake", __dir__)
        end

        # Rails runs `console` blocks only when a Rails console session starts
        # (rails console / bin/rails c), so the console wiring never loads in the
        # web or job processes.
        console do |app|
          require_relative "console"
          Partitia::Dev::Console.setup!(app)
        end
      end
    end
  end
end
