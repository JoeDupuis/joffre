game = Game.find(ActiveRecord::FixtureSet.identify(:playing_game))
%w[Julie Marc Sophie Paul].zip(game.ordered_players) { |name, player| player.user.update!(name:, email_address: "#{name.downcase}@example.com", password: "password", locale: "en") }
Feature.named("glasses_cards").update!(everyone: false)
puts game.id
