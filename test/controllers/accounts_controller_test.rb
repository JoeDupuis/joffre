require "test_helper"

class AccountsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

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

    perform_enqueued_jobs do
      patch account_url, params: { user: { name: "Ginette", email_address: "new@example.com", current_password: "password" } }
    end

    assert_equal [ "Ginette", "one@example.com" ], [ @user.reload.name, @user.email_address ]
    get email_change_path(token: email_change_token)
    assert_equal "one@example.com", @user.reload.email_address
    post email_change_path, params: { token: email_change_token }
    assert_equal "new@example.com", @user.reload.email_address
    get email_change_path(token: email_change_token)
    assert_redirected_to edit_account_path
  end

  test "a new address someone else took meanwhile, or confirmed late, is refused" do
    2.times do
      perform_enqueued_jobs { patch account_url, params: { user: { email_address: "new@example.com", current_password: "password" } } }
    end
    travel(EmailChange::LIFETIME + 1.minute) { post email_change_path, params: { token: email_change_token } }
    assert_equal "one@example.com", @user.reload.email_address

    users(:two).update!(email_address: "new@example.com")
    post email_change_path, params: { token: email_change_token }
    assert_equal "one@example.com", @user.reload.email_address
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

  test "without a password, sensitive changes need a recent sign in" do
    @user.update_columns(password_digest: nil)

    get edit_account_url
    assert_select "input[name='user[current_password]']", 0
    assert_enqueued_emails(1) { patch account_url, params: { user: { email_address: "new@example.com" } } }

    travel 1.hour
    patch account_url, params: { user: { password: "a new password", password_confirmation: "a new password" } }
    assert_response :unprocessable_entity
    assert_select ".error-display li", /sign in again/
    assert_not @user.reload.password_digest?
  end

  test "rejects passwords that differ or are too long" do
    [ [ "a new password", "another password" ], [ "é" * 40, "é" * 40 ] ].each do |password, password_confirmation|
      patch account_url, params: { user: { password:, password_confirmation:, current_password: "password" } }
      assert_response :unprocessable_entity
    end
  end

  private

  def email_change_token
    ActionMailer::Base.deliveries.last.text_part.decoded[/token=(\S+)/, 1].then { |token| CGI.unescape(token) }
  end
end
