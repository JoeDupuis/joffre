require "test_helper"

class TurnNotificationJobTest < ActiveJob::TestCase
  setup do
    @game = games(:full_game)
    @game.update!(status: :bidding)
    @bidder = @game.current_bidder
    @subscription = PushSubscription.create!(user: @bidder.user, endpoint: "https://fcm.googleapis.com/fcm/send/bidder", p256dh_key: "key", auth_key: "auth")
  end

  test "pushes a bid reminder to the player whose turn it is" do
    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_equal [ @subscription.endpoint ], pushes.map { |push| push[:endpoint] }
    message = JSON.parse(pushes.first[:message])
    assert_equal "Full Game: your turn", message["title"]
    assert_equal "Time to make your bid.", message.dig("options", "body")
    assert_equal "/games/#{@game.id}", message.dig("options", "data", "path")
  end

  test "writes the reminder in the player's language" do
    @bidder.user.update!(locale: "fr")

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_equal "Full Game : à vous de jouer", JSON.parse(pushes.first[:message])["title"]
  end

  test "skips players whose turn has already passed" do
    @game.place_bid!(player: @bidder, amount: 7)

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_empty pushes
  end

  test "does nothing when push is not configured" do
    pushes = capture_web_pushes { TurnNotificationJob.perform_now(@bidder) }

    assert_empty pushes
  end
end
