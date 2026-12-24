class AddHideBadWordsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :hide_bad_words, :boolean, default: true, null: false
  end
end
