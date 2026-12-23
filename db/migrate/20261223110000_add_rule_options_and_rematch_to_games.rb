class AddRuleOptionsAndRematchToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :insult_penalty, :boolean, default: false, null: false
    add_column :games, :dealer_can_match, :boolean, default: false, null: false
    add_column :games, :bidder_wins_double_finish, :boolean, default: false, null: false
    add_reference :games, :rematch, foreign_key: { to_table: :games, on_delete: :nullify }
    add_column :tricks, :insulted_team, :integer
  end
end
