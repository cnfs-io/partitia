# Loaded only from the Railtie's `console` block (and specs): nothing here runs in web or
# job processes. The console is Rails' own IRB console; partitia-dev adds to it.
require "rails/commands/console/irb_console"
require_relative "console/console_methods"
require_relative "console/prompt"
require_relative "console/shortcut_planner"

module Partitia
  module Dev
    # The console wiring. The Railtie's `console` block calls Console.setup!(app), which makes
    # the app's console an IRBConsole: Rails' own, which first wires the console `main` and
    # then starts IRB. By then every gem's `console` block has run, so everything a gem
    # contributed through Partitia::Dev.console (model namespaces, models, commands, prompt
    # segments, reset hooks) is in the registries; start drains them, in registration order
    # (gem load order), the one place that touches `main`.
    module Console
      # Rails' IRB console, with `main` wired before IRB starts and the contributed prompt
      # segments after Rails' env in the prompt (%P, see Prompt).
      class IRBConsole < ::Rails::Console::IRBConsole
        def start
          Console.wire(TOPLEVEL_BINDING.receiver)
          Prompt.install!
          super
        end

        def colorized_env
          "#{super}%P"
        end
      end

      module_function

      # Rails reads config.console after the `console` blocks; one an app set itself (another
      # console) is kept.
      def setup!(app)
        app.config.console ||= IRBConsole.new(app)
      end

      # Wire the console `main`: the console methods, the model shortcuts (the registered
      # namespaces' models, loaded namespace by namespace, not the whole app), the commands,
      # the reset hooks; then one line on what there is. Returns the shortcuts' plan.
      def wire(main, out: $stdout)
        main.extend(ConsoleMethods) unless main.is_a?(ConsoleMethods)
        main.install_reload_memo_clear! if defined?(Rails)
        drain_prompt_segments

        Partitia::Dev.namespaces.each { |entry| eager_load(entry[:module]) }
        plan = ShortcutPlanner.plan(Partitia::Dev.namespaces, models: Partitia::Dev.models)
        plan.each { |s| main.def_model_shortcuts(s[:prefix], s[:klass]) }

        Partitia::Dev.commands.each { |cmd| main.define_singleton_method(cmd[:name], &cmd[:body]) }
        Partitia::Dev.before_resets.each { |body| main.before_project_reset(&body) }
        Partitia::Dev.reset_tasks.each { |task_name| main.project_reset_tasks << task_name }

        out.puts hint(plan) unless plan.empty?
        plan
      end

      def hint(plan)
        "shortcuts: #{plan.size} models, type `shortcuts`"
      end

      # One namespace's models (the planner finds them among ActiveRecord::Base's
      # descendants). A namespace the main autoloader does not manage is left as it is.
      def eager_load(mod)
        return unless defined?(Rails) && Rails.respond_to?(:autoloaders)

        Rails.autoloaders.main.eager_load_namespace(mod)
      rescue StandardError => e
        warn "partitia-dev: #{mod} not loaded for shortcuts: #{e.class}: #{e.message}"
      end

      # Each contributed prompt segment (inert { color:, body: } data on
      # Partitia::Dev.prompt_segments) into Prompt, which renders them.
      def drain_prompt_segments
        Partitia::Dev.prompt_segments.each do |seg|
          Prompt.register_segment(color: seg[:color], &seg[:body])
        end
        Partitia::Dev.prompt_segments.clear
      end
    end
  end
end
