require "test_helper"

class EarlyNoticesControllerTest < ActionDispatch::IntegrationTest
  ANDROID = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36" }.freeze

  setup do
    @user = users(:one)
    sign_in_as(@user)
    Feature.named("early_notice").switch(true)
  end

  test "players see the notice until they close it" do
    get root_url
    assert_select ".early-notice .title", "Joffre is still new"
    assert_select ".early-notice a[href=?]", new_problem_path(from: root_path), text: "Tell us!"
    assert_select ".early-notice a[href=?]", changelog_path

    get games_url
    assert_select ".early-notice"

    delete early_notice_url, headers: { "Referer" => games_url }
    assert_redirected_to games_url

    [ root_url, games_url ].each do |url|
      get url
      assert_select ".early-notice", 0
    end

    sign_in_as(users(:two))
    get root_url
    assert_select ".early-notice"
  end

  test "the notice goes away for everyone with its switch" do
    Feature.named("early_notice").switch(false)
    [ root_url, games_url ].each do |url|
      get url
      assert_select ".early-notice", 0
    end
  end

  test "the Android invitation waits until the notice is closed" do
    get root_url, headers: ANDROID
    assert_select ".early-notice"
    assert_select ".android-card", 0

    delete early_notice_url, headers: ANDROID
    get root_url, headers: ANDROID
    assert_select "#android_invitation"
  end

  test "signed-out visitors can't close it" do
    sign_out
    delete early_notice_url
    assert_redirected_to new_session_url
  end
end
