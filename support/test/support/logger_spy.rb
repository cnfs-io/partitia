# Stands in for a Logger and records every call, as [level, message].
class LoggerSpy
  LEVELS = %i[debug info warn error fatal unknown].freeze

  attr_reader :calls

  def initialize = @calls = []

  LEVELS.each do |level|
    define_method(level) { |message = nil, &block| @calls << [ level, message || block&.call ]; true }
  end

  def messages(level) = calls.filter_map { |lvl, message| message if lvl == level }
end
