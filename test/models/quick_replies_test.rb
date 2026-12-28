require "test_helper"

class QuickRepliesTest < ActiveSupport::TestCase
  Table = Struct.new(:bidding?, :last_trick, :previous_trick, :active_player, :you, :game, keyword_init: true) do
    def teammate?(player) = player == :us
  end

  test "bidding gets neutral phrases and no emojis, whatever the last trick was" do
    replies = QuickReplies.new(table(bidding?: true, last_trick: trick(:us, [ :red, 0 ])))

    assert_equal :bidding, replies.moment
    assert_not replies.emojis?
  end

  test "a zero in the last trick picks the phrases for the side that won it" do
    assert_equal :red_zero_won, moment(trick(:us, [ :red, 0 ]))
    assert_equal :red_zero_lost, moment(trick(:them, [ :red, 0 ]))
    assert_equal :brown_zero_taken, moment(trick(:us, [ :brown, 0 ]))
    assert_equal :brown_zero_given, moment(trick(:them, [ :brown, 0 ]))
    assert_equal :play, moment(trick(:us, [ :green, 0 ]))
    assert_equal :play, moment(nil)
  end

  test "the trick before still counts while the next one is played" do
    assert_equal :red_zero_won, QuickReplies.new(table(previous_trick: trick(:us, [ :red, 0 ]))).moment
  end

  test "is slow only while someone else has to play" do
    game = Game.new(turn_started_at: Time.current)

    assert_predicate QuickReplies.new(table(active_player: :left, you: :you, game:)), :slow?
    assert_not_predicate QuickReplies.new(table(active_player: :you, you: :you, game:)), :slow?
    assert_not_predicate QuickReplies.new(table(active_player: nil, you: :you, game:)), :slow?
  end

  test "every reply can be sent and has a text in both languages" do
    game = games(:playing_game)

    QuickReplies::ALL.each do |phrase|
      message = game.messages.build(user: game.users.first, phrase:)
      assert_predicate message, :valid?
      %i[ en fr ].each { |locale| assert I18n.exists?("games.messages.phrases.#{phrase}", locale, fallback: false), "#{phrase} in #{locale}" }
    end
  end

  private

  def table(**state)
    Table.new(bidding?: false, **state)
  end

  def moment(trick)
    QuickReplies.new(table(last_trick: trick)).moment
  end

  def trick(winner, *cards)
    TrickSummary.new(cards: cards.map { |suite, rank| Card.new(suite:, rank:) }, winner:, value: 1)
  end
end
