require "test_helper"

class BotBanterTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @me = users(:one)
    Feature.named("all_in_bot").add([ @me ])
    Feature.named("bot_banter").add([ @me ])
    @game = Game.create!(name: "Banter", players: [ Player.new(user: @me, owner: true, dealer: true) ])
  end

  test "the all-in bot always takes the first bot seat for a chosen player" do
    @game.seat_bots!(1)
    assert_equal [ Bot::ALL_IN ], bots.map(&:name)

    @game.seat_bots!(2)
    assert_equal 1, bots.map(&:name).count(Bot::ALL_IN)
  end

  test "the all-in bot stays away from everyone else and from strangers" do
    Feature.named("all_in_bot").memberships.destroy_all
    @game.seat_bots!(3)
    assert_not_includes bots.map(&:name), Bot::ALL_IN

    Feature.named("all_in_bot").add([ @me ])
    public_game = Game.new(name: "Public", public: true)
    assert_not Bot.all_in_for?(public_game)
  end

  test "a rematch follows the switch of whoever starts it" do
    @game.players.create!(user: users(:two))
    @game.seat_bots!(2)
    @game.update!(status: :done)
    assert_not_includes @game.rematch!(users(:two)).users.map(&:name), Bot::ALL_IN

    @game.update!(rematch: nil)
    Feature.named("all_in_bot").memberships.destroy_all
    Bot.recast(@game)
    assert_not_includes bots.map(&:name), Bot::ALL_IN

    Feature.named("all_in_bot").add([ @me ])
    mine = Game.find(@game.id).rematch!(@me)
    assert_includes mine.users.map(&:name), Bot::ALL_IN
    assert_equal 4, mine.users.distinct.count
  end

  test "the all-in bot can go to 12 whatever the lowest bid" do
    options = Bot::View.new(seat: 1, hand: 255, dealer: 0, dealer_must_bid: true, minimum: 5).bid_options(Bot::Style[:all_in].raises)
    assert_includes options, 12
  end

  test "a bot teases someone who passes" do
    start
    lucky { pass(first_bidder) }

    assert_equal [ "sitting" ], lines
    assert_not_equal first_bidder.user, @game.messages.sole.user
  end

  test "a bot that already passed teases nobody" do
    start
    last = three_pass

    line = lucky { Bot::Banter.after_bid(@game, @game.bids.build(player: last, amount: nil)) }
    assert_includes [ nil, last.user ], line&.fetch(:user)
  end

  test "most passes go by in silence" do
    start
    pass(first_bidder, chance: false)

    assert_empty lines
  end

  test "taking it for the least as the last to bid always gets a line" do
    start
    last = three_pass
    line = lucky(false) { Bot::Banter.after_bid(@game, @game.bids.create!(player: last, amount: @game.minimum_bid)) }

    assert_equal "sitting", line[:phrase]
    assert_not_equal last.user, line[:user]
  end

  test "only the all-in bot announces its own big bid" do
    start
    all_in = @game.players.find { |player| player.user.name == Bot::ALL_IN }
    line = ->(player, amount) { Bot::Banter.after_bid(@game, @game.bids.build(player:, amount:)) }

    assert_equal({ user: all_in.user, phrase: "all_in" }, line.(all_in, 9))
    assert_nil line.(all_in, 8)
    assert_nil line.(@game.players.find_by(user: @me), 9)
  end

  test "one line a hand and four a game" do
    start
    line = { user: bots.first, phrase: :sitting }
    2.times { Bot::Banter.say(@game, line) }
    assert_equal 1, lines.size

    @game.messages.update_all(hand_number: 0)
    3.times { |index| @game.messages.create!(line).update!(hand_number: -index) }
    Bot::Banter.say(@game, line)
    assert_equal 4, lines.size
  end

  test "nobody hears the bots without the switch" do
    start
    other = users(:two)
    seat = @game.players.where.not(user: @me).last
    seat.update!(user: other)
    Bot::Banter.say(@game, { user: bots.first, phrase: :sitting })
    heard = ->(user) { TableTalk.new(@game, @game.players.find_by(user:)).messages_after(0).size }

    assert_equal 1, heard.(@me)
    assert_equal 0, heard.(other)
    assert_equal 0, Message.unread_by(@me).count

    @game.messages.delete_all
    Feature.named("bot_banter").memberships.destroy_all
    Bot::Banter.say(@game, { user: bots.first, phrase: :sitting })
    assert_empty lines
  end

  test "people cannot send the bots' lines" do
    assert_not @game.messages.build(user: @me, phrase: "sitting").valid?
  end

  test "a slow player at the table is hurried once" do
    start
    me = @game.players.find_by(user: @me)
    until @game.turn_player == me
      @game.bids.create!(player: @game.turn_player, amount: nil)
      @game = Game.find(@game.id)
    end
    me.update!(last_seen_at: nil)
    Bot::Banter.hurry(@game, @game.turn_key)
    assert_empty lines

    me.update!(last_seen_at: Time.current)
    @game = Game.find(@game.id)
    Bot::Banter.hurry(@game, "another turn")
    assert_empty lines

    2.times { Bot::Banter.hurry(@game, @game.turn_key) }
    assert_equal [ "hurry" ], lines
  end

  test "nobody is hurried in slow games" do
    start
    assert_enqueued_with(job: HurryJob) { Bot::Banter.wait_for(@game) }

    @game.update!(turn_limit: :slow)
    assert_no_enqueued_jobs(only: HurryJob) { Bot::Banter.wait_for(@game) }
  end

  private

  def start
    @game.seat_bots!(3)
    @game.update!(status: :bidding)
    @game = Game.find(@game.id)
  end

  def bots
    @game.users.reload.select(&:bot?)
  end

  def lines
    @game.messages.from_bots.pluck(:phrase)
  end

  def first_bidder
    @first_bidder ||= @game.current_bidder
  end

  def three_pass
    3.times do
      @game.bids.create!(player: @game.current_bidder, amount: nil)
      @game = Game.find(@game.id)
    end
    @game.current_bidder
  end

  def pass(player, chance: true)
    lucky(chance) { perform_enqueued_jobs(only: BanterJob) { @game.place_bid!(player:, amount: nil) } }
  end

  def lucky(answer = true)
    original = Bot::Banter.method(:lucky?)
    Bot::Banter.define_singleton_method(:lucky?) { answer }
    yield
  ensure
    Bot::Banter.define_singleton_method(:lucky?, original)
  end
end
