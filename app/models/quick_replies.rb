class QuickReplies
  MOMENTS = {
    bidding: %w[ hello good_luck one_minute thanks ],
    play: %w[ nice oops thanks one_minute ],
    red_zero_won: %w[ nice what_a_trick thanks_partner no_hard_feelings ],
    red_zero_lost: %w[ ouch what_a_trick nice it_happens ],
    brown_zero_taken: %w[ ouch thanks_for_the_gift oops it_happens ],
    brown_zero_given: %w[ my_pleasure no_hard_feelings oops it_happens ],
    slow: %w[ still_there no_rush coffee_break one_minute ],
    hand_over: %w[ nice phew so_close thanks ],
    game_over: %w[ good_game bravo one_more thanks_everyone ]
  }.freeze
  EMOJIS = %w[ clap laugh wow yikes heart ].freeze
  ALL = (MOMENTS.values.flatten + EMOJIS).uniq.freeze

  def initialize(table)
    @table = table
  end

  def moment
    return :bidding if @table.bidding?

    zero_moment || :play
  end

  def emojis?
    !@table.bidding?
  end

  def slow?
    @table.active_player.present? && @table.active_player != @table.you && @table.game.turn_started_at.present?
  end

  def waited
    ((Time.current - @table.game.turn_started_at) * 1000).round
  end

  private

  def zero_moment
    trick = @table.last_trick || @table.previous_trick
    return unless trick

    yours = @table.teammate?(trick.winner)
    if trick.cards.any?(&:joffre?)
      yours ? :red_zero_won : :red_zero_lost
    elsif trick.cards.any?(&:kaiser?)
      yours ? :brown_zero_taken : :brown_zero_given
    end
  end
end
