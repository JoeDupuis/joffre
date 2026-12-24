require "test_helper"

class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  test "should get new" do
    get new_registration_url
    assert_response :success
  end

  test "should create user with valid data" do
    assert_difference("User.count") do
      post registration_url, params: { user: { name: "Test User", email_address: "test@example.com", password: "password123", password_confirmation: "password123" } }
    end

    assert_redirected_to root_url
    assert_not_nil cookies[:session_id]
  end

  test "should not create user with invalid data" do
    assert_no_difference("User.count") do
      post registration_url, params: { user: { name: "", email_address: "invalid", password: "short", password_confirmation: "different" } }
    end

    assert_response :unprocessable_entity
  end

  test "should not create user with duplicate email" do
    user = users(:one)

    assert_no_difference("User.count") do
      post registration_url, params: { user: { name: "Another User", email_address: user.email_address, password: "password123", password_confirmation: "password123" } }
    end

    assert_response :unprocessable_entity
  end

  test "the bot check stays off the page without keys" do
    get new_registration_url
    assert_select "[data-controller=turnstile]", false
  end

  test "the bot check follows the page's language" do
    with_turnstile do
      get new_registration_url, headers: { "Accept-Language" => "fr-CA" }
      assert_select "[data-controller=turnstile][data-turnstile-language-value=fr][data-turnstile-site-key-value=test-site-key]"
    end
  end

  test "should create user who passes the bot check" do
    with_turnstile do |tokens|
      assert_difference("User.count") { sign_up("cf-turnstile-response" => "token") }
      assert_equal [ "token" ], tokens
      assert_redirected_to root_url
    end
  end

  test "should not create user without the bot check" do
    with_turnstile do
      assert_no_difference("User.count") { sign_up }
      assert_response :unprocessable_entity
      assert_select ".error-display li", /not a robot/
    end
  end

  test "should not create user who fails the bot check" do
    with_turnstile({ success: false, "error-codes": [ "timeout-or-duplicate" ] }) do
      assert_no_difference("User.count") { sign_up("cf-turnstile-response" => "token") }
      assert_response :unprocessable_entity
      assert_select "input[name='user[name]'][value='Test User']"
    end
  end

  private

  def sign_up(params = {})
    post registration_url, params: { user: { name: "Test User", email_address: "test@example.com", password: "password123", password_confirmation: "password123" }, **params }
  end
end
