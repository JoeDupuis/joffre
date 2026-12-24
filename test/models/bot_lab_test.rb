require "test_helper"

class BotLabTest < ActiveSupport::TestCase
  setup do
    @game = Game.create!(name: "Studied", players: [ Player.new(user: users(:one), owner: true, dealer: true) ])
    users(:two, :stranger_one, :stranger_two).each { |user| @game.players.create!(user:) }
    @game.update!(status: :bidding)
  end

  test "looks at a recorded hand the way the player saw it" do
    views = []
    @game.place_bid!(player: @game.current_bidder, amount: 7)
    3.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }
    32.times do
      player = @game.active_player
      views << Bot::View.of(@game, player)
      @game.play_card!(player.playable_cards.first)
    end

    study = BotLab::Study.new(sample: 0)
    hand = PlayedHand.played.sole
    again = hand.moves.card.map { |move| study.view_at(hand, move) }
    describe = ->(view) { [ view.seat, view.hand, view.bid, view.bids, view.declarer, view.trump, view.unseen, view.played, view.on_table ] }
    assert_equal views.map(&describe), again.map(&describe)
    assert_match "1 hands, 4 bids and 32 cards", study.report
    assert_match "Player #{users(:one).id}: gives up", BotLab::Study.new(sample: 12).report
  end

  test "finds how eager people are to bid" do
    study = BotLab::Study.new
    random = Random.new(1)
    study.define_singleton_method(:bids) do
      @bids ||= Array.new(400) do
        hand = (0...32).to_a.sample(8, random:).sum { |card| 1 << card }
        BotLab::Study::Bid.new(user_id: 1, hand:, amount: (6 if Bot::Instinct.best_promise(hand) + 1 >= 6), minimum: 6)
      end
    end

    lean, spread = study.best_bidding_fit
    assert_in_delta 1, lean, 0.3
    assert_operator spread, :<, Bot::Belief::BID_SPREAD
  end

  test "habits learn from what a bot worked out" do
    teacher = BotLab::Teacher.new(hands: 1, workers: 1)
    lessons = teacher.lessons
    assert lessons.any?
    teacher.instance_variable_set(:@lessons, lessons * 20)

    weights, before, after = teacher.learn(Array.new(Bot::Habits::LEARNED.size, 0.0))
    assert_equal Bot::Habits::LEARNED.size, weights.size
    assert_operator after, :<, before
  end

  test "two bots are compared on the same cards" do
    result = BotLab.compare(BotLab::Seat.parse("easy-sitter"), BotLab::Seat.parse("easy"), deals: 2, workers: 1)

    assert_equal 2, result.swings.size
    assert_equal 4, result.declared.sum
    assert_match "points a hand", result.to_s
  end
end
