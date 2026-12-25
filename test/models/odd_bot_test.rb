require "test_helper"

class OddBotTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @me = users(:one)
    @family = users(:two)
    @other = users(:stranger_one)
    Feature.named("odd_bot").add([ @me, @family ])
    @game = Game.create!(name: "Odd", players: [ Player.new(user: @me, owner: true, dealer: true) ])
  end

  test "the odd bot sits when everyone at a private table has the switch" do
    @game.players.create!(user: @family)
    @game.seat_bots!(2)

    assert_includes names, Bot::ODD
    assert_equal 4, names.uniq.size
  end

  test "the odd bot stays away from a table with someone else, and from public games" do
    @game.players.create!(user: @other)
    @game.seat_bots!(2)
    assert_not_includes names, Bot::ODD

    @game.players.find_by(user: @other).destroy!
    assert Bot.odd_for?(@game)
    @game.public = true
    assert_not Bot.odd_for?(@game)
  end

  test "the seat goes to a regular bot when someone else joins before the start" do
    @game.seat_bots!(2)
    seat = odd_seat
    @game.players.create!(user: @family)
    assert_equal Bot::ODD, seat.reload.user.name

    @game.players.find_by(user: @family).destroy!
    Game.find(@game.id).players.create!(user: @other)
    assert_includes Bot::REGULARS, seat.reload.user.name
    assert_equal 4, names.uniq.size
  end

  test "the seat goes to a regular bot when someone else takes a seat during the game" do
    Friendship.create!(user: @me, friend: @other, pending: false)
    @game.seat_bots!(3)
    start
    seat = odd_seat
    hand = seat.cards.map(&:code)
    @game.replace_player!(@game.players.where.not(id: seat.id).joins(:user).merge(User.bots).first, @other)

    assert_includes Bot::REGULARS, seat.reload.user.name
    assert_equal hand, seat.cards.reload.map(&:code)
    assert_equal 4, names.uniq.size
  end

  test "a rematch seats the odd bot only for those who have the switch" do
    @game.players.create!(user: @other)
    @game.seat_bots!(2)
    @game.update!(status: :done)
    assert_not_includes @game.rematch!(@me).users.map(&:name), Bot::ODD

    @game.update!(rematch: nil)
    Feature.named("odd_bot").add([ @other ])
    Feature.named("all_in_bot").add([ @me ])
    rematch = Game.find(@game.id).rematch!(@me)
    assert_equal [ Bot::ALL_IN, Bot::ODD ].sort, rematch.players.includes(:user).map(&:user).select(&:bot?).map(&:name).sort

    rematch.update!(status: :done)
    Feature.named("odd_bot").memberships.destroy_all
    Feature.named("all_in_bot").memberships.destroy_all
    again = Game.find(rematch.id).rematch!(@me)
    assert_empty again.users.map(&:name) & [ Bot::ALL_IN, Bot::ODD ]
    assert_equal 4, again.users.distinct.count
  end

  test "a rematch works when the switch went off during the game" do
    @game.seat_bots!(3)
    odd = odd_seat
    me = @game.players.find_by(user: @me)
    [ odd, me, *@game.players.where.not(id: [ odd, me ]) ].each_with_index { |player, order| player.update_columns(order:, dealer: order.zero?) }
    @game.update!(status: :done)
    Feature.named("odd_bot").memberships.destroy_all

    10.times do
      @game.update!(rematch: nil)
      again = Game.find(@game.id).rematch!(@me)
      assert_not_includes again.users.map(&:name), Bot::ODD
      assert_equal 4, again.users.distinct.count
    end
  end

  test "a slip is the second-best card, about one time in twenty" do
    @game.seat_bots!(3)
    start
    @game.bids.create!(player: @game.current_bidder, amount: 6)
    @game = Game.find(@game.id)
    3.times { @game.bids.create!(player: @game.current_bidder, amount: nil) }
    @game.update_columns(status: Game.statuses[:playing])
    view = Bot::View.of(Game.find(@game.id), @game.highest_bid.player)
    brain = ->(slips, seed = 1) { Bot::Brain.new(view, level: Bot::Level[:veteran], style: Bot::Style[:odd].with(slips:), random: Random.new(seed)) }
    ranked = brain.(0).card_values.sort_by { |_, value| -value }.map(&:first)

    assert_equal ranked.second, brain.(1).card
    assert_not_equal ranked.second, brain.(0).card
    assert_in_delta 0.05, Bot::Style[:odd].slips
    assert_equal [ :odd ], Bot::Style::ALL.values.select { |style| style.slips.positive? }.map(&:name)
  end

  test "hiccups come at most twice a game, and only for a table with the switch" do
    @game.seat_bots!(3)
    start
    odd = odd_seat.user
    hiccup = ->(hand) { Bot::Banter.say(@game, { user: odd, phrase: "hiccup_turn", hand_number: hand }) }
    [ 1, 1, 2, 3 ].each(&hiccup)
    assert_equal [ 1, 2 ], @game.messages.from_bots.pluck(:hand_number)

    @game.messages.create!(user: odd, phrase: "hurry")
    assert_equal %w[ hiccup_turn hiccup_turn ], heard_by(@me)

    @game.messages.create!(user: @me, body: "Hi")
    Feature.named("bot_banter").add([ @me ])
    Feature.named("odd_bot").memberships.destroy_all
    assert_equal [ "hurry", nil ], heard_by(@me)

    @game.messages.destroy_all
    hiccup.(4)
    assert_empty @game.messages.reload
  end

  test "hiccups follow the odd bot's own bids and the end of hands" do
    @game.seat_bots!(3)
    start
    odd = odd_seat
    always do
      assert_includes Bot::Banter::HICCUPS[:bid], Bot::Banter.after_bid(@game, @game.bids.build(player: odd))[:phrase]
      assert_nil Bot::Banter.after_bid(@game, @game.bids.build(player: @game.players.find_by(user: @me)))

      @game.bids.create!(player: @game.current_bidder, amount: 9)
      line = Bot::Banter.after_hand(@game)
      assert_equal odd.user, line[:user]
      assert_includes Bot::Banter::HICCUPS[:hand], line[:phrase]
      assert_equal 1, line[:hand_number]
    end
  end

  private

  def start
    @game.reload.update!(status: :bidding)
    @game = Game.find(@game.id)
  end

  def names
    @game.players.reload.map { |player| player.user.name }
  end

  def odd_seat
    @game.players.reload.find { |player| player.user.name == Bot::ODD }
  end

  def heard_by(user)
    TableTalk.new(@game, @game.players.find_by(user:)).messages_after(0).map(&:phrase)
  end

  def always
    original = Bot::Banter.method(:hiccups?)
    Bot::Banter.define_singleton_method(:hiccups?) { true }
    yield
  ensure
    Bot::Banter.define_singleton_method(:hiccups?, original)
  end
end
