require "test_helper"

class DeviceTest < ActiveSupport::TestCase
  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)"
  SAFARI = "#{IPHONE} Version/18.1 Mobile/15E148 Safari/604.1"
  MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.5 Safari/605.1.15"
  ANDROID = "Mozilla/5.0 (Linux; Android 16; Pixel 9; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/158.0.0.0 Mobile Safari/537.36"

  test "without the page's word, names only the phone and the browser" do
    assert_equal "iPhone, Safari 18.1", describe(SAFARI)
    assert_equal "iPhone, Messenger", describe("#{IPHONE} Mobile/22B83 [FBAN/MessengerForiOS;FBAV/484.0]")
    assert_equal "iPhone, Facebook", describe("#{IPHONE} Mobile/22B83 [FBAN/FBIOS;FBAV/484.0]")
    assert_nil describe("curl")
    assert_nil describe(nil)
  end

  test "tells the app from a browser" do
    assert_equal "iPhone app, iOS 18.1", describe(agent(SAFARI, "app"))
    assert_equal "iPhone browser, Safari 18.1", describe(agent(SAFARI, "browser"))
    assert_equal "iPhone browser, Messenger", describe(agent("#{IPHONE} Mobile/22B83 [FBAN/MessengerForiOS;FBAV/484.0]", "browser"))
    assert_equal "Android app, web view 158", describe(agent(ANDROID, "app"))
  end

  test "an iPad that calls itself a Mac is an iPad, and a Mac stays a Mac" do
    assert_equal "iPad app, iOS 26.5", describe(agent(MAC, "ipad-app"))
    assert_equal "iPad browser, Safari 26.5", describe(agent(MAC, "ipad-browser"))
    assert_equal "Mac, Safari 26.5", describe(agent(MAC, "browser"))
  end

  test "ignores anything else in the cookie" do
    assert_equal SAFARI, agent(SAFARI, "junk")
    assert_equal SAFARI, agent(SAFARI, "\xFF")
    assert_equal SAFARI, agent(SAFARI, nil)
    assert_nil agent(nil, "app")
  end

  private

  def describe(user_agent)
    Device.new(user_agent).description
  end

  def agent(user_agent, opened_in)
    Device.agent_of(Struct.new(:user_agent, :cookies).new(user_agent, { "opened_in" => opened_in }.compact))
  end
end
