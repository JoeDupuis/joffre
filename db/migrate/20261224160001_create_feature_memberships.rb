class CreateFeatureMemberships < ActiveRecord::Migration[8.1]
  def change
    create_table :feature_memberships do |t|
      t.references :feature, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }

      t.timestamps
      t.index %i[feature_id user_id], unique: true
    end
  end
end
