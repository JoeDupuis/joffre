class CreatePhotos < ActiveRecord::Migration[8.1]
  def change
    create_table :photos do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :source, null: false
      t.binary :image
      t.datetime :checked_at
      t.timestamps
    end

    add_column :users, :photo_key, :string
    add_index :users, :photo_key, unique: true
  end
end
