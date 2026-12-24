require "test_helper"

module Games
  class MessagesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
      @you, *@others = @game.ordered_players
      sign_in_as(@you.user)
    end

    test "every player gets the same messages" do
      post game_messages_url(@game), params: { message: { body: "Hello table" } }
      assert_response :success

      @others.each do |player|
        sign_in_as(player.user)
        get game_messages_url(@game)
        assert_select "li.message .text", "Hello table"
        assert_select "li.message .name", @you.user.name
      end
    end

    test "tells the table and the other players' game lists" do
      assert_broadcasts(@game.to_gid_param, 1) do
        perform_enqueued_jobs do
          post game_messages_url(@game), params: { message: { phrase: "nice" } }
        end
      end
    end

    test "sends no message text over the live connection" do
      message = capture_broadcasts(@game.to_gid_param) do
        post game_messages_url(@game), params: { message: { body: "Hello table" } }
      end.sole

      assert_includes message, "action=\"talk\""
      assert_not_includes message, "Hello table"
    end

    test "shows phrases in the reader's language" do
      @game.messages.create!(user: @you.user, phrase: "thanks")

      get game_messages_url(@game), headers: { "Accept-Language" => "fr" }

      assert_select "li.message .text", "Merci !"
    end

    test "marks your side but not your own messages as such" do
      @game.players.each { |player| @game.messages.create!(user: player.user, body: "Hi") }

      get game_messages_url(@game)

      assert_select "li.message.-you", 1
      assert_select "li.message.-us", 1
      assert_select "li.message[data-position=partner].-us", 1
      assert_select "li.message .avatar", 3
    end

    test "sends only what comes after the last message shown" do
      first, second = 2.times.map { |n| @game.messages.create!(user: @you.user, body: "Message #{n}") }

      get game_messages_url(@game, after: first.id)

      assert_select "li.message", 1
      assert_select "li#message_#{second.id}"
    end

    test "escapes what players write" do
      @game.messages.create!(user: @you.user, body: "<b>bold</b>")

      get game_messages_url(@game)

      assert_select "li.message .text b", 0
    end

    test "refuses an empty message" do
      assert_no_difference("Message.count") do
        post game_messages_url(@game), params: { message: { body: "  " } }
      end
      assert_response :unprocessable_entity
    end

    test "keeps other people out" do
      outsider = User.create!(name: "Outsider", email_address: "outsider@example.com", password: "password")
      sign_in_as(outsider)

      get game_messages_url(@game)
      assert_response :not_found

      assert_no_difference("Message.count") do
        post game_messages_url(@game), params: { message: { body: "Hi" } }
      end
      assert_response :not_found
    end

    test "has no chat when the others are all bots" do
      User.where(id: @others.map(&:user_id)).update_all(bot: true)

      get game_url(@game)
      assert_select ".chat-button[hidden]"

      User.where(id: @others.first.user_id).update_all(bot: false)
      get game_url(@game)
      assert_select ".chat-button:not([hidden])"
    end

    test "sending the same message again after a lost answer keeps one" do
      assert_difference("Message.count", 1) do
        2.times { post game_messages_url(@game), params: { token: "abc", message: { body: "Hi" } } }
      end
      assert_response :success
      assert_select "li.message", 1
    end

    test "still shows what a player wrote after they left" do
      gone = @others.first
      @game.messages.create!(user: gone.user, body: "Bye")
      name = gone.user.name
      gone.update_columns(user_id: User.create!(name: "Newcomer", email_address: "new@example.com", password: "password").id)

      get game_messages_url(@game)

      assert_select "li.message .name", name
      assert_select "li.message[data-position]", 0
    end

    test "writes in the waiting room and after the game" do
      %i[ pending done ].each do |status|
        @game.update_columns(status: Game.statuses[status])
        assert_difference("Message.count", 1) do
          post game_messages_url(@game), params: { message: { phrase: "good_game" } }
        end
        get game_messages_url(@game)
        assert_response :success
      end
    end

    test "reading clears the count in My Games" do
      message = @game.messages.create!(user: @others.first.user, body: "Hi")

      get games_url
      assert_select ".game-item .unread", /1 new message/

      post game_message_reading_url(@game), params: { message: message.id }
      assert_response :no_content

      get games_url
      assert_select ".game-item .unread", 0
    end
  end
end
