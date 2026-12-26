require "test_helper"

class EarlyNoticesControllerTest < ActionDispatch::IntegrationTest
  ANDROID = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36" }.freeze

  setup do
    Feature.named("android_test").switch(true)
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

    get root_url
    assert_select ".link-list a[href=?]", changelog_path, text: "What’s new"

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

  test "the Android invitation comes first, then the notice" do
    get games_url, headers: ANDROID
    assert_select ".early-notice", 0

    get root_url, headers: ANDROID
    assert_select "#android_invitation"
    assert_select ".early-notice", 0

    cookies[:android_invited] = "1"
    [ root_url, games_url ].each do |url|
      get url, headers: ANDROID
      assert_select ".android-card", 0
      assert_select ".early-notice"
    end
  end

  test "Android players see the notice right away while the app test is closed" do
    Feature.named("android_test").switch(false)
    AndroidTester.create!(user: @user, email_address: "me@gmail.com", added_at: Time.current)
    [ root_url, games_url ].each do |url|
      get url, headers: ANDROID
      assert_select ".android-card", 0
      assert_select ".early-notice"
    end
  end

  test "the way to the app comes before the notice on the home page only" do
    AndroidTester.create!(user: @user, email_address: "me@gmail.com", added_at: Time.current)

    get root_url, headers: ANDROID
    assert_select "#android_ready"
    assert_select ".early-notice", 0

    get games_url, headers: ANDROID
    assert_select ".early-notice"
  end

  test "a browser inside Messenger gets the notice, since it can't show the invitation" do
    messenger = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 7 Pro; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/140.0.0.0 Mobile Safari/537.36 [FB_IAB/Orca-Android;FBAV/520.0.0;]" }
    [ root_url, games_url ].each do |url|
      get url, headers: messenger
      assert_select ".android-card", 0
      assert_select ".early-notice"
    end
  end

  test "signed-out visitors can't close it" do
    sign_out
    delete early_notice_url
    assert_redirected_to new_session_url
  end
end
