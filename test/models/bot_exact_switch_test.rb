require "test_helper"

class BotExactSwitchTest < ActiveSupport::TestCase
  setup do
    @level = Rails.configuration.x.bot_level
    Rails.configuration.x.bot_level = nil
    @me = users(:one)
    @game = Game.create!(name: "Exact", players: [ Player.new(user: @me, owner: true, dealer: true) ])
  end

  teardown { Rails.configuration.x.bot_level = @level }

  test "Lucette, Fernande and Réjean solve exactly in a private game of a chosen player" do
    Feature.named("exact_bots").add([ @me ])

    assert_equal({ "Lucette Bot" => :exact, "Fernande Bot" => :exact, "Réjean Bot" => :exact_loner, "Gérard Bot" => :veteran, "Thérèse Bot" => :simple, "Rosaire Bot" => :veteran }, levels)
    assert_not Bot::Level[:exact_loner].reads_bids
    assert_predicate Bot::Level[:exact_loner].solves, :positive?
  end

  test "bots keep their usual level for everyone else and in public games" do
    assert_equal %i[expert expert loner], levels.values_at("Lucette Bot", "Fernande Bot", "Réjean Bot")

    Feature.named("exact_bots").add([ @me ])
    @game.update_columns(public: true)
    assert_equal %i[expert expert loner], levels.values_at("Lucette Bot", "Fernande Bot", "Réjean Bot")
  end

  private

  def levels
    Bot::NAMES.index_with { |name| Bot.level_of(Player.new(game: @game, user: Bot.named(name))).name }
  end
end
