# frozen_string_literal: true

# Phlex (partitia:ui:install, from fudge's setup; ARCHITECTURE Q4): views in app/views are
# Views::*, components in app/components are Components::*.
module Views
end

module Components
  extend Phlex::Kit
end

{ "app/views" => Views, "app/components" => Components }.each do |path, namespace|
  dir = Rails.root.join(path)
  Rails.autoloaders.main.push_dir(dir, namespace: namespace) if dir.directory?
end
