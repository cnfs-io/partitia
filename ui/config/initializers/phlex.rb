# frozen_string_literal: true

module Views
end

module Components
  extend Phlex::Kit
end

Rails.autoloaders.main.push_dir(
  Partitia::Ui::Engine.root.join("app/views"), namespace: Views
)

Rails.autoloaders.main.push_dir(
  Partitia::Ui::Engine.root.join("app/components"), namespace: Components
)

# The host's own views and components, when it has them: a fresh app has no app/components
# (Zeitwerk refuses a root that does not exist, and the app would not boot; partitia:ui:install
# makes the Phlex setup in D9)
{ "app/views" => Views, "app/components" => Components }.each do |path, namespace|
  dir = Rails.root.join(path)
  Rails.autoloaders.main.push_dir(dir, namespace: namespace) if dir.directory?
end
