require "test_helper"

class AccountDeletionsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "the account page leads to it" do
    get edit_account_path
    assert_select "a[href='#{new_account_deletion_path}']"

    get new_account_deletion_path
    assert_select "input[type=password]"
    assert_select ".note", /bot takes your seat in the #{@user.games.where(status: %i[ bidding playing ]).count} games/
  end

  test "deletes with the password and signs out" do
    post account_deletion_path, params: { password: "password" }

    assert_redirected_to new_session_path
    assert_not User.exists?(@user.id)
    follow_redirect!
    assert_select ".flash-alert", /account is deleted/
    get settings_path
    assert_redirected_to new_session_path(back: settings_path)
  end

  test "a wrong password deletes nothing" do
    post account_deletion_path, params: { password: "wrong" }

    assert_redirected_to new_account_deletion_path
    assert User.exists?(@user.id)
  end

  test "without a password, a recent sign in is enough" do
    @user.update_columns(password_digest: nil)

    get new_account_deletion_path
    assert_select "input[type=password]", 0
    post account_deletion_path

    assert_not User.exists?(@user.id)
  end

  test "without a password or a recent sign in, a link confirms it, even from another browser" do
    @user.update_columns(password_digest: nil)
    travel 1.hour

    get new_account_deletion_path
    assert_select "input[type=submit][value='Email me the link']"
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { post account_deletion_path }
    assert User.exists?(@user.id)

    sign_out
    get account_deletion_path(token:)
    assert_select "strong", @user.email_address
    assert User.exists?(@user.id)

    delete account_deletion_path, params: { token: }
    assert_redirected_to new_session_path
    assert_not User.exists?(@user.id)

    get account_deletion_path(token:)
    assert_redirected_to new_session_path
  end

  test "someone who forgot their password can ask for the link, in their language" do
    @user.update!(locale: "fr")
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { post account_deletion_path, params: { by_email: 1 } }

    assert User.exists?(@user.id)
    assert_equal "Supprimer votre compte Joffre?", ActionMailer::Base.deliveries.last.subject
  end

  test "opening someone else's link keeps you signed in" do
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { post account_deletion_path, params: { by_email: 1 } }
    sign_in_as(users(:two))

    delete account_deletion_path, params: { token: }

    assert_redirected_to root_path
    assert_not User.exists?(@user.id)
    get settings_path
    assert_response :success
  end

  test "signed out, it explains what happens and comes back after signing in" do
    sign_out
    get new_account_deletion_path
    assert_response :success
    assert_select "h1", /Joffre/
    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to root_url
    delete session_path

    get new_account_deletion_path(sign_in: 1)
    assert_redirected_to new_session_path(back: new_account_deletion_path(sign_in: 1))
    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to new_account_deletion_url(sign_in: 1)

    delete session_path
    post account_deletion_path
    assert_redirected_to new_session_path
    assert User.exists?(@user.id)
  end

  private

  def token
    CGI.unescape(ActionMailer::Base.deliveries.last.text_part.decoded[/token=(\S+)/, 1])
  end
end
