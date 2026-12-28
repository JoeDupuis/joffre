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

  test "names a public game after the other players" do
    @game.update!(public: true)
    names = @game.players.map(&:user).without(@bidder.user).map { |user| PlayerNames.new([ user ]).label(user) }

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    title = JSON.parse(pushes.first[:message])["title"]
    assert_match(/\AWith .*: your turn\z/, title)
    names.each { |name| assert_includes title, name }
  end

  test "writes the reminder in the player's language" do
    @bidder.user.update!(locale: "fr")

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_equal "Full Game : à vous de jouer", JSON.parse(pushes.first[:message])["title"]
  end

  test "writes to each device in its own language when the player never picked one" do
    @subscription.update!(locale: "en")
    PushSubscription.create!(user: @bidder.user, endpoint: "https://fcm.googleapis.com/fcm/send/french", p256dh_key: "key", auth_key: "auth", locale: "fr")

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    titles = pushes.to_h { |push| [ push[:endpoint].split("/").last, JSON.parse(push[:message])["title"] ] }
    assert_equal({ "bidder" => "Full Game: your turn", "french" => "Full Game : à vous de jouer" }, titles)
  end

  test "mentions messages the player hasn't read" do
    2.times { @game.messages.create!(user: @game.players.where.not(id: @bidder.id).first.user, phrase: "still_there") }

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_equal "Time to make your bid. 2 new messages.", JSON.parse(pushes.first[:message]).dig("options", "body")
  end

  test "skips players whose turn has already passed" do
    @game.place_bid!(player: @bidder, amount: 7)

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_empty pushes
  end

  test "waits while the player has the table open" do
    @bidder.seen!

    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_empty pushes
    assert_enqueued_with job: TurnNotificationJob, args: [ @bidder, @game.turn_key, 1 ]
  end

  test "alerts on the recheck once the player has left the table" do
    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder, @game.turn_key) } }

    assert_equal 1, pushes.size
  end

  test "alerts a player whose table stays open but who does not act" do
    @bidder.seen!

    pushes = with_vapid_keys do
      capture_web_pushes { TurnNotificationJob.perform_now(@bidder, @game.turn_key, TurnNotificationJob::MAX_RECHECKS) }
    end

    assert_equal 1, pushes.size
  end

  test "the recheck of an earlier turn stays silent" do
    @bidder.seen!

    assert_no_enqueued_jobs only: TurnNotificationJob do
      assert_empty with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder, "earlier-turn") } }
    end
  end

  test "does nothing when push is not configured" do
    pushes = without_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@bidder) } }

    assert_empty pushes
  end

  test "a failing device does not stop the others" do
    laptop = PushSubscription.create!(user: @bidder.user, endpoint: "https://updates.push.services.mozilla.com/wpush/v2/laptop", p256dh_key: "key", auth_key: "auth")
    delivered = []
    failing = @subscription.endpoint
    original = WebPush.method(:payload_send)
    WebPush.define_singleton_method(:payload_send) do |**options|
      raise WebPush::PushServiceError.new(Struct.new(:body).new("down"), "fcm.googleapis.com") if options[:endpoint] == failing
      delivered << options[:endpoint]
    end

    with_vapid_keys { TurnNotificationJob.perform_now(@bidder) }

    assert_equal [ laptop.endpoint ], delivered
    assert PushSubscription.exists?(@subscription.id)
  ensure
    WebPush.define_singleton_method(:payload_send, original)
  end
end
