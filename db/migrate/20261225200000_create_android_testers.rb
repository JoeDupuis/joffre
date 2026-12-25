class CreateAndroidTesters < ActiveRecord::Migration[8.1]
  def change
    create_table :android_testers do |t|
      t.references :user, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.string :email_address, null: false
      t.datetime :added_at

      t.timestamps
    end
  end
end
