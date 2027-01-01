require "test_helper"

class TimeZonesControllerTest < ActionDispatch::IntegrationTest
  test "starts on Eastern time and can be changed from the settings" do
    sign_in_as(users(:one))
    get settings_url
    assert_select ".settings-panel select[name=time_zone] option[selected][value='America/Toronto']"

    patch time_zone_path, params: { time_zone: "America/Vancouver" }, headers: { "HTTP_REFERER" => settings_url }
    assert_redirected_to settings_url
    assert_equal "America/Vancouver", users(:one).reload.time_zone
  end

  test "refuses an unknown time zone" do
    sign_in_as(users(:one))
    patch time_zone_path, params: { time_zone: "Mars/Base" }

    assert_equal I18n.t("time_zones.update.failure"), flash[:alert]
    assert_equal "America/Toronto", users(:one).reload.time_zone
  end

  test "requires signing in" do
    patch time_zone_path, params: { time_zone: "America/Vancouver" }
    assert_response :redirect
    assert_equal "America/Toronto", users(:one).reload.time_zone
  end

  test "dates follow the player's time zone" do
    users(:one).passkeys.create!(external_id: "abc", host: "www.example.com", public_key: "key", sign_count: 0, created_at: Time.utc(2027, 1, 1, 6))
    sign_in_as(users(:one))

    get edit_account_url
    assert_select ".passkey .hint", /January 01, 2027/

    users(:one).update!(time_zone: "America/Vancouver")
    get edit_account_url
    assert_select ".passkey .hint", /December 31, 2026/
  end

  test "chat times carry the player's own clock" do
    game = games(:one)
    user = game.users.find_by(bot: false)
    message = game.messages.create!(user:, body: "Allo", token: "a", created_at: Time.utc(2027, 1, 1, 20))
    user.update!(time_zone: "America/Vancouver")
    sign_in_as(user)

    get game_messages_url(game)
    assert_match "2027-01-01T13:00:00-07:00", response.body
  end

  test "every time zone has a name in both languages" do
    I18n.available_locales.product(User::TIME_ZONES).each do |locale, zone|
      assert I18n.exists?("time_zones.names.#{zone}", locale, fallback: false), "#{zone} in #{locale}"
      assert ActiveSupport::TimeZone[zone]
    end
  end
end
