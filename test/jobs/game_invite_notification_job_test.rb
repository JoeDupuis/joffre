require "test_helper"

class GameInviteNotificationJobTest < ActiveJob::TestCase
  setup do
    @game = games(:one)
    @player = players(:game_one_player_two)
    @subscription = PushSubscription.create!(user: @player.user, endpoint: "https://fcm.googleapis.com/fcm/send/invitee", p256dh_key: "key", auth_key: "auth")
  end

  test "tells the invited player who added them" do
    pushes = with_vapid_keys { capture_web_pushes { GameInviteNotificationJob.perform_now(@player) } }

    push = pushes.find { |delivered| delivered[:endpoint] == @subscription.endpoint }
    message = JSON.parse(push[:message])
    assert_equal "Game One: you're in", message["title"]
    assert_equal "User One added you to the game.", message.dig("options", "body")
    assert_equal "/games/#{@game.id}", message.dig("options", "data", "path")
  end

  test "writes the alert in the player's language" do
    @player.user.update!(locale: "fr")

    pushes = with_vapid_keys { capture_web_pushes { GameInviteNotificationJob.perform_now(@player) } }

    assert_equal "User One vous a ajouté à la partie.", JSON.parse(pushes.last[:message]).dig("options", "body")
  end

  test "stays quiet once the game has started" do
    @game.update_column(:status, Game.statuses[:bidding])

    pushes = with_vapid_keys { capture_web_pushes { GameInviteNotificationJob.perform_now(@player) } }

    assert_empty pushes
  end
end
