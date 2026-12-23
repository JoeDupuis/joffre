require "test_helper"

class AccountsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "edit" do
    get edit_account_url

    assert_response :success
    assert_select "input[name='user[current_password]']:not([value])"
  end

  test "changes the name without a password" do
    patch account_url, params: { user: { name: "Ginette", email_address: @user.email_address, password: "", password_confirmation: "", current_password: "" } }

    assert_redirected_to edit_account_url
    assert_equal "Ginette", @user.reload.name
  end

  test "needs the current password to change the email" do
    patch account_url, params: { user: { name: @user.name, email_address: "new@example.com", current_password: "wrong" } }

    assert_response :unprocessable_entity
    assert_select "form", text: /current password is needed/
    assert_not_equal "new@example.com", @user.reload.email_address

    patch account_url, params: { user: { name: @user.name, email_address: "new@example.com", current_password: "password" } }

    assert_equal "new@example.com", @user.reload.email_address
  end

  test "changing the password signs out other devices" do
    other = @user.sessions.create!

    patch account_url, params: { user: { password: "a new password", password_confirmation: "a new password", current_password: "password" } }

    assert_redirected_to edit_account_url
    assert @user.reload.authenticate("a new password")
    assert_not Session.exists?(other.id)
    get edit_account_url
    assert_response :success
  end

  test "rejects a short password" do
    patch account_url, params: { user: { password: "short", password_confirmation: "short", current_password: "password" } }

    assert_response :unprocessable_entity
    assert @user.reload.authenticate("password")
  end
end
