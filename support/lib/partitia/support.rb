require_relative "support/version"
require_relative "support/config"
require_relative "support/engine"
require_relative "support/redaction_config"
require_relative "support/urn_config"
require_relative "support/logging"
require_relative "support/instrumentable"
require_relative "support/navigation"
require_relative "support/features"
require_relative "support/system_page"
require_relative "support/rate_limit"
require_relative "support/extensions"
require_relative "support/actor"
require_relative "support/recorded"
require_relative "support/telemetry"
require_relative "support/railtie" if defined?(Rails::Railtie)
require "active_support/core_ext/string/inflections"

# Partitia::Support is the lean foundation gem for the CNFS family — the active_support
# analogue. It carries dependency-light primitives that other CNFS gems and the
# apps can depend on freely, in any environment.
module Partitia
  module Support
    # Whether a gem's production boot checks run (ARCHITECTURE §4: production refuses
    # a missing or development-only secret). True in production, except while Rails'
    # Dockerfile precompiles assets: it sets SECRET_KEY_BASE_DUMMY and has no real
    # credentials or ENV, so a check there would fail the image build. One rule for
    # every gem. `env` defaults to Rails.env (nil without Rails: false).
    def self.production_boot_checks?(env = (::Rails.env if defined?(::Rails) && ::Rails.respond_to?(:env)))
      env.to_s == "production" && ENV["SECRET_KEY_BASE_DUMMY"].to_s.empty?
    end

    # Derive a component tag from a fully-qualified class/module name. A family's constants
    # (component_namespaces: Partitia, and the top-level module of every engine that includes
    # Partitia::Support::Engine) are tagged by family and engine: `"Partitia::Cognito::Session"`
    # => `"partitia_cognito"`, `"Appwork::Crm::Deal"` => `"appwork_crm"` (with an appwork engine
    # loaded). Any other name is tagged by its first segment, partitia-prefixed:
    # `"Okf::Button"` => `"partitia_okf"` (an already-prefixed segment is left as-is).
    # Anonymous or nameless classes (name nil or empty), and the bare `Partitia` module, fall
    # back to `"partitia"`.
    #
    # The Logging mixin keys off this rule for its tag. Telemetry (Partitia::Support::Telemetry)
    # subscribes to every family, so a gem's log tags and trace
    # instrumentation-library names stay aligned.
    def self.component_tag(name)
      segments = name.to_s.split("::")
      family = segments.first if component_namespaces.include?(segments.first) && segments.size > 1
      segments.shift if family
      segment = segments.first&.underscore
      return "partitia" if segment.nil? || segment.empty? || segment == "partitia"
      return "#{family.underscore}_#{segment}" if family && family != "Partitia"

      segment.start_with?("partitia_") ? segment : "partitia_#{segment}"
    end
  end
end
