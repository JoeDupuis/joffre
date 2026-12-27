require "test_helper"

class IphoneInvitationsTest < ActionDispatch::IntegrationTest
  STORE = "https://apps.apple.com/ca/app/id6851938980"
  APPLE = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)"
  SAFARI = { "User-Agent" => "#{APPLE} Version/26.5 Mobile/15E148 Safari/604.1" }.freeze
  CHROME = { "User-Agent" => "#{APPLE} CriOS/158.0.7204.119 Mobile/15E148 Safari/604.1" }.freeze
  MESSENGER = { "User-Agent" => "#{APPLE} Mobile/22G86 [FBAN/MessengerLiteForiOS;FBAV/520.0.0]" }.freeze
  HOME_SCREEN = { "User-Agent" => "#{APPLE} Mobile/15E148" }.freeze
  MAC = { "User-Agent" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.5 Safari/605.1.15" }.freeze
  WINDOWS = { "User-Agent" => "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36" }.freeze
  ANDROID = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36" }.freeze

  test "signed-out visitors get the App Store badge in every iPhone browser" do
    [ SAFARI, CHROME, MESSENGER, HOME_SCREEN ].each do |headers|
      get new_session_url, headers: headers
      assert_select "#iphone_card:not([hidden]) .store-badge[href='#{STORE}'] img[src*=app-store-en]", 1
    end
  end

  test "signed-in players get a link to the app and can close it" do
    sign_in_as(users(:one))
    [ SAFARI, CHROME ].each do |headers|
      get root_url, headers: headers
      assert_select "#iphone_card:not([hidden]) .button[href='#{STORE}']", 1
      assert_select "#iphone_card .store-badge", 0
    end

    delete iphone_invitation_url
    assert_redirected_to root_url
    get root_url, headers: SAFARI
    assert_select "#iphone_card", 0
  end

  test "an iPad looks like a Mac, so the page decides" do
    get new_session_url, headers: MAC
    assert_select "#iphone_card[hidden]", 1
  end

  test "Android and other countries don't get it" do
    get new_session_url, headers: ANDROID
    assert_select "#iphone_card", 0
    assert_select ".store-links", 1
    get new_session_url, headers: SAFARI.merge("CF-IPCountry" => "US")
    assert_select "#iphone_card", 0
    get new_session_url, headers: ANDROID.merge("CF-IPCountry" => "US")
    assert_select ".store-links", 0
    get new_session_url, headers: SAFARI.merge("CF-IPCountry" => "CA")
    assert_select "#iphone_card", 1
  end

  test "signed-out visitors on any other device get the App Store badge too" do
    [ MAC, ANDROID, WINDOWS ].each do |headers|
      get new_session_url, headers: headers
      assert_select ".store-links .store-badge[href='#{STORE}']", 1
    end

    get new_session_url, headers: SAFARI
    assert_select ".store-links", 0

    sign_in_as(users(:one))
    get root_url, headers: WINDOWS
    assert_select ".store-links", 0
  end

  test "someone who follows a link to a game isn't sent away from it" do
    get new_session_url(back: games_path), headers: SAFARI
    assert_select "#iphone_card", 0
    get new_session_url(back: games_path), headers: MAC
    assert_select ".store-links", 0
  end

  test "a tracking code on the address doesn't hide it" do
    get root_url(fbclid: "abc"), headers: SAFARI
    assert_redirected_to new_session_url
    get new_session_url, headers: SAFARI
    assert_select "#iphone_card", 1
  end

  test "the badge follows the language" do
    get new_session_url, headers: SAFARI.merge("Accept-Language" => "fr-CA")
    assert_select "#iphone_card .store-badge img[src*=app-store-fr]"
  end
end
