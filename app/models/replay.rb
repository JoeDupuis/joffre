class Replay
  LIMIT = 16

  attr_reader :game, :player

  def initialize(game, player)
    @game = game
    @player = player
  end

  def opening_table
    return current_table if current_table.urgent?

    move = moves_from(player.seen_move).first
    return current_table if move.nil? || move == latest

    PastTable.new(game, player, move)
  end

  def current_table
    @current_table ||= GameTable.new(game, player)
  end

  def tables_after(number)
    all_tables_after([ number, player.seen_move - 1 ].max)
  end

  def all_tables_after(number)
    past_tables(moves_from(number + 1))
  end

  def tables_since_your_move
    past_tables(moves_from(your_last_number))
  end

  def anything_since_your_move?
    latest.present? && moves_from(your_last_number).many?
  end

  def latest
    @latest ||= game.moves.order(:number).last
  end

  private

  def your_last_number
    game.moves.where(player:, by_bot: false, kind: [ :bid, :card ]).maximum(:number) || 0
  end

  def past_tables(moves)
    moves.reject { |move| move.number >= latest.number }.map { |move| PastTable.new(game, player, move) }
  end

  def moves_from(number)
    return [] unless latest

    game.moves.where(number: [ number, latest.number - LIMIT, first_visible_number ].max..).order(:number).to_a
  end

  def first_visible_number
    return 0 unless game.hide_last_trick?

    @first_visible_number ||= begin
      gone = [ player.seen_move - 1, player.cleared_move ].max
      cards = game.moves.card.where(number: ..gone).order(number: :desc).limit(Game::SEATS)
      cards.find(&:takes_trick?)&.number.to_i + 1
    end
  end
end
