class CreateGroups < ActiveRecord::Migration[8.1]
  def change
    create_table :groups do |t|
      t.string :name, null: false, collation: "NOCASE", index: { unique: true }

      t.timestamps
    end
  end
end
