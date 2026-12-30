# frozen_string_literal: true

# RubyUI (partitia:ui:install, as ruby_ui:install writes it). Its components are this app's
# source, in app/components/ruby_ui/<name>/ (bin/rails generate ruby_ui:component <Name> adds
# one); partitia-ui's screens use them.
module RubyUI
  extend Phlex::Kit
end

# Allow using RubyUI instead RubyUi
Rails.autoloaders.main.inflector.inflect(
  "ruby_ui" => "RubyUI"
)

# Allow using RubyUI::ComponentName instead Components::RubyUI::ComponentName
Rails.autoloaders.main.push_dir(
  Rails.root.join("app/components/ruby_ui"), namespace: RubyUI
)

# Allow using RubyUI::ComponentName instead RubyUI::ComponentName::ComponentName
Rails.autoloaders.main.collapse(Rails.root.join("app/components/ruby_ui/*"))
