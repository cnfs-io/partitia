# COVERAGE=1: line coverage of the engine's app/ and lib/, to coverage/. bin/rails requires
# this before the app loads (bin/rails test loads it for test:prepare), test_helper again.
return if ENV["COVERAGE"].to_s.empty?

require "simplecov"

SimpleCov.start do
  root File.expand_path("..", __dir__)
  coverage_dir ENV.fetch("COVERAGE_DIR", "coverage")
  skip "/test/"
  cover "{app,lib}/**/*.rb"
end
