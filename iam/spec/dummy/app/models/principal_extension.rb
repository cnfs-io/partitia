# The dummy host's extension of iam's Principal (config/initializers/extensions.rb)
module PrincipalExtension
  extend ActiveSupport::Concern

  included do
    scope :named, ->(name) { where(name: name) }
  end

  def dummy_greeting = "Hello, #{name}"
end
