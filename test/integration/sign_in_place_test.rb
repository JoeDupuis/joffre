require "test_helper"

class SignInPlaceTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:stranger_one)
    @link = join_game_path(games(:one).game_code)
  end

  test "switching browsers on a sign in page keeps the game" do
    get @link
    assert_select "a[href=?]", password_session_path(back: @link)
    get password_session_path(back: @link)
    assert_select "a[href=?]", new_session_path(back: @link)
    assert_select "a[data-controller=real-browser][href^='intent://www.example.com#{@link}#Intent;']"

    [ new_session_path(back: @link), password_session_path(back: @link) ].each do |page|
      reset!
      get page
      post session_path, params: { email_address: @user.email_address, password: "nope" }
      assert_redirected_to password_session_path(back: @link)
      post session_path, params: { email_address: @user.email_address, password: "password" }
      assert_redirected_to @link
    end
  end

  test "a browser that is already signed in goes straight to the game" do
    sign_in_as(@user)
    [ new_session_path(back: @link), password_session_path(back: @link), sign_in_request_path(back: @link) ].each do |page|
      get page
      assert_redirected_to @link
    end

    get password_session_path
    assert_response :success
  end

  test "the code page keeps the game in another browser" do
    get @link
    post sign_in_request_path, params: { email_address: @user.email_address }
    assert_redirected_to sign_in_request_path(back: @link)

    reset!
    get sign_in_request_path(back: @link)
    assert_redirected_to new_session_path(back: @link)
  end

  test "an address that can't be read doesn't break signing in" do
    get games_path, env: { "PATH_INFO" => "/join/a|b" }
    assert_equal "http://www.example.com/join/a|b", session[:return_to_after_authenticating]
    get password_session_path
    assert_response :success
    post sign_in_request_path, params: { email_address: @user.email_address }
    assert_redirected_to sign_in_request_path
  end

  test "never leaves for another site" do
    [ "https://evil.test/", "//evil.test", "/\\evil.test", "evil.test", "javascript:alert(1)", "/%", "/ x" ].each do |place|
      reset!
      get new_session_path(back: place)
      assert_response :success
      post session_path, params: { email_address: @user.email_address, password: "password" }
      assert_equal "www.example.com", URI(response.location).host
    end

    get new_session_path(back: { a: "b" })
    assert_response :success
  end
end
