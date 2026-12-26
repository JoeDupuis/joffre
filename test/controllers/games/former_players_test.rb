require "test_helper"

module Games
  class FormerPlayersTest < ActionDispatch::IntegrationTest
    setup do
      @people = users(:one, :two, :stranger_one, :stranger_two)
      @game = Game.create!(name: "Swap", players: [ Player.new(user: @people.first, owner: true, dealer: true) ])
      @people.drop(1).each { |user| @game.players.create!(user:) }
      @game.update!(status: :bidding)
      @bidder = @game.current_bidder
      @former = @bidder.user
      @bot = Bot.named("Lucette Bot")
      sign_in_as(users(:one))
    end

    test "the score history and hand result keep the name of the person who bid" do
      play_hand
      hand_over_seat

      get game_url(@game)

      assert_select ".score-history .bidder", text: @former.name
      assert_select "#round-result .lede", text: /\A\s*#{@former.name}’s team bid 7/
    end

    test "a hand bid by the person who left is not shown as yours" do
      play_hand
      newcomer = users(:no_friends)
      Friendship.create!(user: users(:one), friend: newcomer, pending: false)
      @game.replace_player!(@game.players.find(@bidder.id), newcomer)
      sign_out
      sign_in_as(newcomer)

      get game_url(@game)

      assert_select ".score-history .bidder", text: @former.name
      assert_select "#round-result .lede", text: /\A\s*#{@former.name}’s team bid 7/
    end

    test "a bidder who comes back on the other team is named" do
      play_hand
      @game.replace_player!(@game.players.find(@bidder.id), @bot)
      other = @game.players.where.not(team: @bidder.team).find_by!(owner: false)
      other.update!(user: @former)
      sign_out
      sign_in_as(@former)

      get game_url(@game)

      assert_select "#round-result .lede", text: /\A\s*#{@former.name}’s team bid 7/
    end

    test "a hand played before hands were recorded shows who has the seat" do
      play_hand
      @game.played_hands.each(&:destroy!)

      get game_url(@game)

      assert_select ".score-history .bidder", text: @former.name
    end

    test "a deleted account leaves no name in the score history" do
      play_hand
      AccountDeletion.new(@former).perform

      I18n.available_locales.each do |locale|
        users(:one).update!(locale:)
        get game_url(@game)

        assert_select ".score-history .bidder", text: I18n.t("games.table.former_player", locale:)
        assert_select "#round-result .lede", text: /7/
        assert_not_includes css_select("#round-result .lede").text, "%{"
      end
    end

    test "the replay says who made the move, even after the seat changed hands" do
      @game.place_bid!(player: @bidder, amount: 7)
      hand_over_seat
      @game.place_bid!(player: @game.current_bidder, amount: nil)

      get game_moves_url(@game, after: 1)

      assert_equal "#{@former.name} bids 7", css_select("template").first["data-caption"]
      assert_equal [ @former.name, @bot.name ], css_select(".auction .who").map { |who| who.text.strip }
    end

    private

    def play_hand
      @game.place_bid!(player: @bidder, amount: 7)
      3.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }
      32.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
      @game.players.update_all(seen_move: @game.moves.maximum(:number))
    end

    def hand_over_seat
      @game.replace_player!(@game.players.find(@bidder.id), @bot)
    end
  end
end
