class CreateFeatureGroups < ActiveRecord::Migration[8.1]
  def change
    create_table :feature_groups do |t|
      t.references :feature, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :group, null: false, foreign_key: { on_delete: :cascade }

      t.timestamps
      t.index %i[feature_id group_id], unique: true
    end
  end
end
