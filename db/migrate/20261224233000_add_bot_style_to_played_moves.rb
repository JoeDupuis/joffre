class AddBotStyleToPlayedMoves < ActiveRecord::Migration[8.1]
  def change
    add_column :played_moves, :bot_level, :string
    add_column :played_moves, :bot_style, :string
  end
end
