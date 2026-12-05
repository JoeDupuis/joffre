class AddLastHandTrickToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :last_hand_trick, :json
  end
end
