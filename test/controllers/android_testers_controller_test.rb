require "test_helper"

class AndroidTestersControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    Feature.named("android_test").switch(true)
    @tester = AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")
    users(:two).update!(locale: "fr")
    sign_in_as(users(:one))
  end

  test "only admins get in" do
    get android_testers_url
    assert_response :not_found
    assert_no_enqueued_emails { patch android_tester_url(@tester), params: { email_address: "two@gmail.com" } }
    assert_response :not_found
    assert_not @tester.reload.added?
  end

  test "lists the people and sends the welcome email" do
    users(:one).update!(admin: true)
    I18n.available_locales.each do |locale|
      users(:one).update!(locale:)
      get android_testers_url
      assert_select "#android_tester_#{@tester.id}", /two@gmail.com/
    end

    perform_enqueued_jobs { patch android_tester_url(@tester), params: { email_address: "two@gmail.com" } }
    assert @tester.reload.added?
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "two@gmail.com" ], mail.to
    assert_equal "Votre application Joffre est prête", mail.subject
    [ mail.text_part, mail.html_part ].each do |part|
      assert_includes part.decoded, AndroidTester::LINK
      assert_includes part.decoded, new_android_test_path
    end

    added_at = @tester.added_at
    travel 1.day do
      assert_enqueued_emails(1) { patch android_tester_url(@tester), params: { email_address: "two@gmail.com" } }
      assert_equal added_at, @tester.reload.added_at
    end

    users(:two).update!(android_app_opened_at: Time.current)
    get android_testers_url
    assert_select "#android_tester_#{@tester.id} button", 0
  end

  test "nobody can be added while the test is closed" do
    users(:one).update!(admin: true)
    Feature.named("android_test").switch(false)
    get android_testers_url
    assert_select "#android_tester_#{@tester.id} button", 0

    assert_no_enqueued_emails { patch android_tester_url(@tester), params: { email_address: "two@gmail.com" } }
    assert_not @tester.reload.added?
  end

  test "an address changed in the meantime is not marked as added" do
    users(:one).update!(admin: true)
    @tester.update!(email_address: "new@gmail.com")

    assert_no_enqueued_emails { patch android_tester_url(@tester), params: { email_address: "two@gmail.com" } }
    assert_not @tester.reload.added?
  end
end
