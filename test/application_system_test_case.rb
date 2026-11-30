# frozen_string_literal: true

ENV['SYSTEM_TEST'] = '1'
require 'test_helper'

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # After a test signs up with a new password, Chrome's leaked-password check
  # can grab keyboard and mouse input, so the next test's fill_in and click_on
  # never reach the page. Turn the password manager off entirely.
  driven_by :selenium, using: :headless_chrome, screen_size: [1400, 900] do |options|
    options.add_preference('credentials_enable_service', false)
    options.add_preference('profile.password_manager_enabled', false)
    options.add_preference('profile.password_manager_leak_detection', false)
  end

  # Public pages are sent with "public, max-age=86400" and one Chrome is shared
  # by every test, so without this a test can get a page cached by an earlier
  # test with different data.
  setup do
    page.driver.browser.execute_cdp('Network.enable')
    page.driver.browser.execute_cdp('Network.setCacheDisabled', cacheDisabled: true)
  end
end
