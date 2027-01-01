require "test_helper"

class AccountDeletionTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @user = users(:one) }

  test "a bot takes the seat in a game in progress and keeps the hand" do
    game = games(:playing_game)
    seat = players(:playing_game_player_one)
    card = game.cards.where(player: seat).first
    players(:playing_game_player_two).update!(voted_to_end: true)

    delete_account

    seat.reload
    assert seat.user.bot?
    assert_equal [ 1, 1 ], [ seat.team, seat.order ]
    assert_not seat.owner?
    assert_not game.reload.owner.bot?
    assert_equal seat, card.reload.player if card
    assert_equal 0, game.end_votes
  end

  test "the bot plays when it was their turn" do
    game = games(:full_game)
    game.update!(status: :bidding)
    bidder = game.reload.turn_player

    assert_enqueued_with(job: BotTurnJob, args: [ game ]) { AccountDeletion.new(bidder.user).perform }
    assert Game.find(game.id).turn_player.user.bot?
  end

  test "a finished game stays for the others, who can play again with the bot" do
    game = games(:playing_game)
    game.update_columns(status: Game.statuses[:done])

    delete_account

    assert players(:playing_game_player_one).reload.user.bot?
    assert_equal 4, game.reload.rematch!(users(:two)).players.count
  end

  test "a lobby passes to someone else, who can still start it" do
    game = games(:full_game)

    delete_account

    assert_equal 3, game.players.count
    assert game.owner
    game.seat_bots!(1)
    game.reload.update!(status: :bidding)
    assert game.bidding?
  end

  test "a game with nobody else, or only bots, goes away" do
    game = Game.create!(name: "Alone")
    game.players.create!(user: @user, owner: true, dealer: true)
    game.seat_bots!(3)
    game.update!(status: :bidding)

    delete_account

    assert_not Game.exists?(game.id)
  end

  test "nothing personal is left" do
    other = users(:two)
    @user.sessions.create!
    @user.messages.create!(game: games(:playing_game), body: "Bonjour")
    Photo.create!(user: @user, source: "removed")
    SignInLink.send_to(@user.email_address)
    games(:one).invitations.create!(user: users(:stranger_two), inviter: @user, team: 1)
    games(:two).invitations.create!(user: @user, inviter: other, team: 1)
    report = ErrorReport.record_message(:feedback, "Broken", user: @user, screenshot: Screenshot.new(user: @user, image: "jpeg"))

    delete_account

    assert_not User.exists?(@user.id)
    assert_nil report.events.sole.user
    assert_empty SignInLink.where(email_address: @user.email_address)
    User.connection.tables.each do |table|
      User.connection.foreign_keys(table).select { |key| key.to_table == "users" }.each do |key|
        left = User.connection.select_value("SELECT COUNT(*) FROM #{table} WHERE #{key.column} = #{@user.id}")
        assert_equal 0, left, "#{table}.#{key.column}"
      end
    end
  end

  test "every table that points at a player says what happens when the account goes" do
    handled = User.reflect_on_all_associations.select { |association| association.options[:dependent] }.map { |association| [ association.klass.table_name, association.foreign_key.to_s ] }

    User.connection.tables.each do |table|
      User.connection.foreign_keys(table).select { |key| key.to_table == "users" && key.on_delete.nil? }.each do |key|
        assert_includes handled, [ table, key.column ]
      end
    end
  end

  test "a token stops working after a while, or when the email changes" do
    token = Rails.application.message_verifier(:account_deletion).generate([ @user.id, @user.email_address ], expires_in: AccountDeletion::LIFETIME)

    assert_equal @user, AccountDeletion.find(token).user
    travel(AccountDeletion::LIFETIME + 1.minute) { assert_nil AccountDeletion.find(token) }
    @user.update!(email_address: "new@example.com")
    assert_nil AccountDeletion.find(token)
    assert_nil AccountDeletion.find("nope")
  end

  private

  def delete_account
    AccountDeletion.new(@user).perform
  end
end
