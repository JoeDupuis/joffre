require "test_helper"

class SettingsControllerTest < ActionDispatch::IntegrationTest
  test "requires signing in" do
    get settings_url
    assert_redirected_to new_session_path(back: settings_path)
  end

  test "gathers language, sounds, turn alerts and the account" do
    sign_in_as(users(:one))
    get settings_url

    assert_select ".settings-panel form[action='#{locale_path}'] button.segment", 2
    assert_select ".settings-panel [data-controller=sounds]"
    assert_select ".settings-panel .push-toggle", PushSubscription.enabled? ? 1 : 0
    assert_select ".settings-panel a[href='#{edit_account_path}']"
    assert_select ".settings-panel form[action='#{session_path}']"
    assert_select "a[href='#{error_reports_path}']", 0
    assert_select "a[href='#{features_path}']", 0
  end

  test "every signed in screen links to the settings" do
    sign_in_as(users(:one))

    [ root_url, games_url, friendships_url, new_game_url, edit_account_url, game_url(games(:one)) ].each do |page|
      get page
      assert_select "a.settings-link[href='#{settings_path}']", 1
    end
  end

  test "changing language comes back to the settings" do
    sign_in_as(users(:one))
    patch locale_path, params: { locale: "fr" }, headers: { "HTTP_REFERER" => settings_url }

    assert_redirected_to settings_url
  end
end
