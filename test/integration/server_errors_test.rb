require "test_helper"

class ServerErrorsTest < ActionDispatch::IntegrationTest
  setup do
    @subscriber = ErrorReportSubscriber.new
    Rails.error.subscribe(@subscriber)
  end

  teardown { Rails.error.unsubscribe(@subscriber) }

  test "a crash is saved with the player, the game and the page" do
    game = games(:playing_game)
    user = players(:playing_game_player_one).user
    sign_in_as(user)
    Replay.define_singleton_method(:new) { |*| raise "boom" }

    assert_raises(ActionView::Template::Error) { get game_url(game) }

    event = ErrorReport.last.latest_event
    assert_equal [ user, game, "GET /games/#{game.id}" ], [ event.user, event.game, event.page ]
    assert_equal "GamesController#show", ErrorReport.last.source
    assert_equal "RuntimeError", ErrorReport.last.error_class
    assert_predicate event.request_id, :present?
  ensure
    Replay.singleton_class.remove_method(:new)
  end

  test "an expired form is saved for players but not for strangers" do
    ActionController::Base.allow_forgery_protection = true
    assert_no_difference("ErrorReport.count") { post problem_url }

    sign_in_as(users(:one))
    post problem_url

    assert_equal [ "ActionController::InvalidAuthenticityToken", users(:one) ], [ ErrorReport.last.error_class, ErrorReport.last.latest_event.user ]
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
