class Seating
  TEAMS = [ 1, 2 ].freeze
  TEAM_SIZE = Game::SEATS / TEAMS.size

  attr_reader :players, :unseated

  def initialize(game)
    @players = game.players.includes(:user).order(:id).to_a
    empty = Game::SEATS - @players.size
    @vacancies = TEAMS.index_with { |team| (TEAM_SIZE - players_in(team).size).clamp(0, empty) }
    @held = TEAMS.index_with { [] }
    hold_seats(game.invitations.pending.includes(:user, :inviter).order(:id).to_a)
  end

  def players_in(team)
    players.select { |player| player.team == team }
  end

  def invitations_in(team)
    @held[team]
  end

  def free_in(team)
    @vacancies[team] - @held[team].size
  end

  def free
    TEAMS.sum { |team| free_in(team) }
  end

  def full?
    players.size >= Game::SEATS
  end

  def free_team(wanted = nil)
    (TEAMS.include?(wanted) ? [ wanted ] : TEAMS).find { |team| free_in(team).positive? }
  end

  def team_for(user)
    TEAMS.find { |team| @held[team].any? { |invitation| invitation.user_id == user.id } } ||
      free_team || TEAMS.find { |team| @vacancies[team].positive? }
  end

  private

  def hold_seats(invitations)
    waiting = invitations.reject { |invitation| hold(invitation, invitation.team) }
    @unseated = waiting.reject { |invitation| TEAMS.any? { |team| hold(invitation, team) } }
  end

  def hold(invitation, team)
    @held[team] << invitation if free_in(team).positive?
  end
end
