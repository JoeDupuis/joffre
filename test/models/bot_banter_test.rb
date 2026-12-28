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
    @game.public = true
    @game.players.find { |player| player.user.name == Bot::ALL_IN }.update!(user: Bot.free_for(@game))
    mine = Game.find(@game.id).rematch!(@me)
    assert_includes mine.users.map(&:name), Bot::ALL_IN
    assert_equal 4, mine.users.distinct.count
  end

  test "the all-in bot can go to 12 whatever the lowest bid" do
    options = Bot::View.new(seat: 1, hand: 255, dealer: 0, dealer_must_bid: true, minimum: 5).bid_options(Bot::Style[:all_in].raises)
    assert_includes options, 12
  end

  test "passing gets no line while the hand goes on" do
    start
    perform_enqueued_jobs(only: BanterJob) { @game.place_bid!(player: @game.current_bidder, amount: nil) }

    assert_empty lines
  end

  test "an opponent teases someone who bid low and made a lot" do
    start
    taker = @game.current_bidder
    @game.bids.create!(player: taker, amount: 7)

    assert_teased(taker) { 8 }
    assert_nil line_after(7)
    @game.bids.last.update_columns(amount: 8)
    assert_nil line_after(10)
  end

  test "an opponent teases someone who passed with nearly all the high cards" do
    start
    passer = pass
    @game.bids.create!(player: @game.current_bidder, amount: 9)
    hold_high_cards(passer, 5)
    assert_teased(passer) { 9 }

    hold_high_cards(passer, 4)
    assert_nil line_after(9)
  end

  test "passing over a partner's bid is not playing it safe" do
    start
    @game.bids.create!(player: @game.current_bidder, amount: 9)
    @game = Game.find(@game.id)
    pass
    partner = pass
    hold_high_cards(partner, 6)

    assert_nil line_after(9)
  end

  test "a pass after a 12 was forced" do
    start
    @game.bids.create!(player: @game.current_bidder, amount: 12)
    @game = Game.find(@game.id)
    @game.dealer_can_match = true
    passer = @game.current_bidder
    @game.bids.new(player: passer, amount: nil).save!(validate: false)
    hold_high_cards(passer, 6)

    assert_nil line_after(9)
  end

  test "the bots keep quiet in public games" do
    start
    @game.messages.create!(user: bots.first, phrase: "hurry")
    @game.update_columns(public: true)
    Bot::Banter.say(@game, { user: bots.first, phrase: "sitting" })

    assert_equal [ "hurry" ], lines
    assert_empty TableTalk.new(@game, @game.players.find_by(user: @me)).messages_after(0)
  end

  test "the line belongs to the hand that just ended" do
    start
    @game.bids.create!(player: @game.current_bidder, amount: 6)
    line = line_after(9)
    @game.round_scores.create!(number: 1, team: 1, score: 9, points_taken: 9, bid_amount: 6, bidder: @game.highest_bid.player)

    perform_enqueued_jobs(only: BanterJob) { Bot::Banter.say_soon(@game, line) }
    assert_equal 1, @game.messages.from_bots.sole.hand_number
  end

  test "the last card of a hand sets the line off" do
    start
    @game.bids.create!(player: @game.current_bidder, amount: 6)
    original = Bot::Banter.method(:played_sitting)
    all_in = @game.players.find { |player| player.user.name == Bot::ALL_IN }
    Bot::Banter.define_singleton_method(:played_sitting) { |game| game.players.where.not(team: all_in.team).first }
    @game = Game.find(@game.id)
    @game.place_bid!(player: @game.current_bidder, amount: nil) while Game.find(@game.id).bidding? && (@game = Game.find(@game.id))
    32.times do
      assert_no_enqueued_jobs(only: BanterJob)
      @game = Game.find(@game.id)
      @game.play_card!(@game.current_trick.playable_cards(@game.active_player).first)
    end

    assert_enqueued_jobs 1, only: BanterJob
  ensure
    Bot::Banter.define_singleton_method(:played_sitting, original)
  end

  test "playing it safe is called at most twice a game, with hands in between" do
    start
    call = ->(hand) { Bot::Banter.say(@game, { user: bots.first, phrase: "sitting", hand_number: hand }) }

    [ 1, 2, 3, 4, 5, 9 ].each(&call)
    assert_equal [ 1, 4 ], @game.messages.from_bots.pluck(:hand_number)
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
    line = { user: bots.first, phrase: :hurry }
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

  test "a player is not hurried while the next hand is being dealt" do
    start
    outside = @game.class.connection.open_transactions
    inside = nil
    @game.define_singleton_method(:turn_player) { inside = self.class.connection.open_transactions; nil }

    Bot::Banter.hurry(@game, @game.turn_key)

    assert_operator inside, :>, outside
    assert_empty lines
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

  def line_after(points)
    original = Game.instance_method(:team_round_points)
    Game.define_method(:team_round_points) { |_| points }
    Bot::Banter.after_hand(@game)
  ensure
    Game.define_method(:team_round_points, original)
  end

  def assert_teased(player)
    line = line_after(yield)
    assert_equal "sitting", line[:phrase]
    assert_not_equal player.team, @game.players.find_by(user: line[:user]).team
  end

  def hold_high_cards(player, count)
    other = @game.players.where(team: player.team).where.not(id: player.id).first
    high = @game.cards.where(rank: [ 6, 7 ]).ids
    @game.cards.where(id: high).update_all(player_id: other.id)
    @game.cards.where(id: high.first(count)).update_all(player_id: player.id)
  end

  def pass
    player = @game.current_bidder
    @game.bids.create!(player:, amount: nil)
    @game = Game.find(@game.id)
    player
  end
end
