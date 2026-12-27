require "test_helper"

class AndroidTestsControllerTest < ActionDispatch::IntegrationTest
  ANDROID = { "User-Agent" => "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36" }.freeze

  setup do
    Feature.named("android_test").switch(true)
    @user = users(:one)
    sign_in_as(@user)
  end

  test "the invitation is only for Android browsers that haven't shown it" do
    get root_url
    assert_select ".android-card", 0

    get root_url, headers: ANDROID
    assert_select "#android_invitation[hidden]"

    cookies[:android_invited] = "1"
    get root_url, headers: ANDROID
    assert_select ".android-card", 0
  end

  test "opening the app is remembered and ends the invitation everywhere" do
    get root_url, headers: ANDROID
    assert_select "[data-controller=android-visit]"

    post android_visit_url, headers: ANDROID
    assert_response :no_content
    opened = @user.reload.android_app_opened_at
    assert opened

    travel 1.day do
      post android_visit_url, headers: ANDROID
      assert_equal opened, @user.reload.android_app_opened_at
    end

    get root_url, headers: ANDROID
    assert_select ".android-card", 0
    assert_select "[data-controller=android-visit]", 0
  end

  test "someone who said yes sees where they are on every Android browser" do
    get new_android_test_url
    assert_select "input[type=email][value=?]", @user.email_address

    post android_test_url, params: { android_tester: { email_address: " Someone@Gmail.com " } }
    assert_redirected_to root_url
    tester = @user.reload.android_tester
    assert_equal "someone@gmail.com", tester.email_address

    cookies[:android_invited] = "1"
    get root_url, headers: ANDROID
    assert_select "#android_waiting strong", "someone@gmail.com"

    tester.add!("someone@gmail.com")
    get root_url, headers: ANDROID
    assert_select "#android_ready a[href=?]", AndroidTester::LINK

    post android_test_url, params: { android_tester: { email_address: "other@gmail.com" } }
    get root_url, headers: ANDROID
    assert_select "#android_waiting strong", "other@gmail.com"
    assert_equal 1, AndroidTester.count
  end

  test "an admin can start over, and only for themselves" do
    AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")
    AndroidTester.create!(user: @user, email_address: "one@gmail.com")
    @user.update!(android_app_opened_at: Time.current)
    cookies[:android_invited] = "1"

    delete android_visit_url, headers: ANDROID
    assert_response :not_found
    assert @user.reload.android_app_opened_at

    @user.update!(admin: true)
    delete android_visit_url, headers: ANDROID
    assert_redirected_to root_url
    get root_url, headers: ANDROID
    assert_select "#android_invitation"
    assert_equal [ users(:two) ], AndroidTester.all.map(&:user)
  end

  test "nothing shows and nobody can sign up while the test is closed" do
    Feature.named("android_test").switch(false)
    get root_url, headers: ANDROID
    assert_select ".android-card", 0

    get new_android_test_url
    assert_redirected_to root_url
    assert_no_difference("AndroidTester.count") { post android_test_url, params: { android_tester: { email_address: "a@gmail.com" } } }
    assert_redirected_to root_url

    [ nil, Time.current ].each do |added_at|
      AndroidTester.where(user: @user).delete_all
      AndroidTester.create!(user: @user, email_address: "a@gmail.com", added_at:)
      get root_url, headers: ANDROID
      assert_select ".android-card", 0
    end
  end

  test "with the switch on for one player, only that player is invited and can sign up" do
    feature = Feature.named("android_test")
    feature.switch(false)
    feature.add([ @user ])
    get root_url, headers: ANDROID
    assert_select "#android_invitation"
    get root_url
    assert_select ".android-card", 0
    post android_test_url, params: { android_tester: { email_address: "one@gmail.com" } }
    assert @user.reload.android_tester

    sign_in_as(users(:two))
    get root_url, headers: ANDROID
    assert_select ".android-card", 0
    assert_no_difference("AndroidTester.count") { post android_test_url, params: { android_tester: { email_address: "two@gmail.com" } } }
    assert_redirected_to root_url
  end

  test "a bad address is refused" do
    post android_test_url, params: { android_tester: { email_address: "nope" } }
    assert_response :unprocessable_entity
    assert_select ".error-display"
    assert_nil @user.reload.android_tester
  end

  test "nobody new is invited once the places are taken" do
    replacing(AndroidTester, :room?, -> { false }) do
      get root_url, headers: ANDROID
      assert_select ".android-card", 0

      post android_test_url, params: { android_tester: { email_address: "a@gmail.com" } }
      assert_redirected_to root_url
      assert_nil @user.reload.android_tester
    end
  end

  test "the screens are in french" do
    @user.update!(locale: "fr")
    get root_url, headers: ANDROID
    assert_select "#android_invitation h2", "Essayez l’application Android"
    get new_android_test_url
    assert_select "h1", "L’application Android"
  end
end
