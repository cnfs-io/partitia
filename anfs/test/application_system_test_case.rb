require "test_helper"

# The pages as a browser gets them, through Capybara's rack_test driver: no browser is started
# (the screenshots in docs/screenshots are taken with Playwright's headless shell instead), so
# what JavaScript adds (the dropdown, the sheet, filters submitting as they change) is not driven
# here; every page works without it, and that is what these tests hold.
class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :rack_test
end
