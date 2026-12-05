require "test_helper"
require "capybara/selenium/driver_specializations/chrome_driver"

Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => error
    raise unless error.message.include?("is not a valid URL")

    execute_cdp("Storage.clearDataForOrigin", origin: Capybara.current_session.server.base_url, storageTypes: "all")
  end
end)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ] do |options|
    options.add_preference("credentials_enable_service", false)
    options.add_preference("profile.password_manager_enabled", false)
    options.add_preference("profile.password_manager_leak_detection", false)
  end

  def queue_adapter_for_test
    ActiveJob::QueueAdapters::InlineAdapter.new
  end
end
