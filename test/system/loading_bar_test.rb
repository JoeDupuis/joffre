require "application_system_test_case"

class LoadingBarTest < ApplicationSystemTestCase
  setup { users(:one).update!(password: "password") }

  test "the loading bar goes away after a page change that interrupts another" do
    sign_in

    execute_script <<~JS
      Turbo.config.drive.progressBarDelay = 1500
      Turbo.visit("/settings")
      Turbo.visit("/games")
    JS
    assert_current_path games_path
    sleep 2.5
    assert_no_selector ".turbo-progress-bar", visible: :all
  end

  private

  def sign_in
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    assert_selector "body[data-player='#{users(:one).id}']"
  end
end
