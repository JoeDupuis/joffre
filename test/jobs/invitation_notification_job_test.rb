require "test_helper"

class InvitationNotificationJobTest < ActiveJob::TestCase
  setup do
    @game = games(:one)
    @friend = users(:stranger_two)
    Friendship.create!(user: users(:one), friend: @friend, pending: false)
    @invitation = @game.invite!(@friend, by: users(:one))
    PushSubscription.create!(user: @friend, endpoint: "https://fcm.googleapis.com/fcm/send/invitee", p256dh_key: "key", auth_key: "auth")
  end

  test "tells the friend who invited them and opens the answer page" do
    message = JSON.parse(pushes.sole[:message])

    assert_equal "User One invited you to play", message["title"]
    assert_equal "Join or decline: Game One", message.dig("options", "body")
    assert_equal "/join/ONE001", message.dig("options", "data", "path")
  end

  test "stays quiet once the invite was answered" do
    @invitation.declined!

    assert_empty pushes
  end

  private

  def pushes
    with_vapid_keys { capture_web_pushes { InvitationNotificationJob.perform_now(@invitation) } }
  end
end
