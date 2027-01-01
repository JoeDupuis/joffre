require "test_helper"

class SteadyTableTest < ActionDispatch::IntegrationTest
  self.use_transactional_tests = false

  setup do
    @game = games(:playing_game)
    sign_in_as(users(:one))
    play_card
  end

  teardown do
    Move.delete_all
    Session.delete_all
  end

  test "a move made while the table is drawn is left for the next update" do
    draws = play_while_drawing { get game_moves_url(@game, after: 1) }

    assert_equal 1, draws
    assert_equal 2, @game.moves.maximum(:number)
    assert_table move: 1

    get game_moves_url(@game, after: 1)

    assert_table move: 2
  end

  test "a move made while the page is drawn is left for the next update" do
    play_while_drawing { get game_url(@game) }

    assert_select ".table-app[data-live-table-move-value='1']"
    assert_select ".trick > .slot.-filled", 1

    get game_moves_url(@game, after: 1)

    assert_table move: 2
  end

  test "drawing a table does not hold up other players" do
    waited = nil
    play_while_drawing(timing: ->(seconds) { waited = seconds }) { get game_moves_url(@game, after: 1) }

    assert_operator waited, :<, 2
  end

  private

  def play_card
    game = Game.find(@game.id)
    game.play_card!(game.active_player.playable_cards.first)
  end

  def play_while_drawing(timing: nil)
    draws = 0
    test = self
    original = Replay.instance_method(:current_table)
    Replay.define_method(:current_table) do
      original.bind_call(self).tap do
        next unless (draws += 1) == 1

        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        Thread.new { Rails.application.executor.wrap { test.send(:play_card) } }.join
        timing&.call(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)
      end
    end

    yield
    assert_response :success
    draws
  ensure
    Replay.define_method(:current_table, original)
  end

  def assert_table(move:)
    assert_equal [ move.to_s ], css_select("template").filter_map { |template| template["data-move"] }
    assert_select ".trick > .slot.-filled", move
  end
end
