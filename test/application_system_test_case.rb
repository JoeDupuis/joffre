require "test_helper"
require Rails.root.join("tmp/run/outside_chrome").to_s if ENV["OUTSIDE_CHROME"]
require_relative "test_helpers/shard_test_helper"
require "capybara/selenium/driver_specializations/chrome_driver"

Capybara::Selenium::Driver::ChromeDriver.prepend(Module.new do
  def visit(path)
    if ENV["OUTSIDE_CHROME"] && Capybara.session_name != :default
      @without_passkeys ||= execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "delete window.PublicKeyCredential")
    end
    super
  end

  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError => error
    raise unless error.message.include?("is not a valid URL")

    execute_cdp("Storage.clearDataForOrigin", origin: Capybara.current_session.server.base_url, storageTypes: "all")
  ensure
    resize_window_to(current_window_handle, *ApplicationSystemTestCase::WINDOW_SIZE) if @browser
  end
end)

module OneGameChangeAtATime
  LOCK = Monitor.new

  def with_lock(...)
    LOCK.synchronize { super }
  end

  %i[ seat! give_up_seat! answer! tidy! ].each do |change|
    define_method(change) { |*args, **options| LOCK.synchronize { super(*args, **options) } }
  end

  def render_steady_table(...)
    LOCK.synchronize { super }
  end
end

Game.prepend(OneGameChangeAtATime)
Matchmaking.prepend(OneGameChangeAtATime)
GamesController.prepend(OneGameChangeAtATime)
Games::MovesController.prepend(OneGameChangeAtATime)

class NowOrNeverAdapter < ActiveJob::QueueAdapters::InlineAdapter
  def enqueue_at(...)
  end
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  extend ShardTestHelper

  WINDOW_SIZE = [ 1400, 1400 ]

  parallelize(workers: 1)

  driven_by :selenium, using: :headless_chrome, screen_size: WINDOW_SIZE do |options|
    if ENV["OUTSIDE_CHROME"]
      def options.as_json(...)
        original = args.dup
        super
      ensure
        self.args = original
      end
    end

    options.add_argument("--use-fake-device-for-media-stream")
    options.add_argument("--use-fake-ui-for-media-stream")
    options.add_argument("--mute-audio")
    options.add_preference("credentials_enable_service", false)
    options.add_preference("profile.password_manager_enabled", false)
    options.add_preference("profile.password_manager_leak_detection", false)
  end

  setup { Capybara.default_max_wait_time = 5 }

  teardown do
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @passkey_support) if @passkey_support
  end

  def simulate_passkey_support(platform: false)
    return unless ENV["OUTSIDE_CHROME"]

    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
      window.PublicKeyCredential ??= {
        isUserVerifyingPlatformAuthenticatorAvailable: async () => #{platform},
        isConditionalMediationAvailable: async () => #{platform}
      }
    JS
    @passkey_support = script.fetch("identifier")
  end

  def queue_adapter_for_test
    NowOrNeverAdapter.new
  end
end
