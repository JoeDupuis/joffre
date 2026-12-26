require "test_helper"

class AndroidAdditionsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    Feature.named("android_test").switch(true)
    @tester = AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")
    @link = @tester.for_claude[:link]
  end

  test "the link sends the welcome email once, signed out" do
    assert_enqueued_emails(1) { post @link, headers: { "User-Agent" => "curl/8.5.0" } }
    assert_response :no_content
    assert @tester.reload.added?

    assert_no_enqueued_emails { post @link }
    assert_response :not_found
  end

  test "a link for an old address, a late link or a made-up one does nothing" do
    travel(3.days) { post @link }
    assert_response :not_found
    @tester.update!(email_address: "new@gmail.com")
    [ @link, android_addition_url(token: "nope") ].each do |link|
      assert_no_enqueued_emails { post link }
      assert_response :not_found
    end
    assert_not @tester.reload.added?
  end
end
