class RemovePasswordDigestFromGames < ActiveRecord::Migration[8.1]
  def change
    remove_column :games, :password_digest, :string
  end
end
