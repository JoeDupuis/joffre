class AddCopiedAtToPlayedHands < ActiveRecord::Migration[8.1]
  def change
    add_column :played_hands, :copied_at, :datetime
    add_index :played_hands, :copied_at
  end
end
