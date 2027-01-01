class CreateScreenshots < ActiveRecord::Migration[8.1]
  def change
    create_table :screenshots do |t|
      t.references :error_event, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.binary :image, null: false
      t.timestamps
    end
  end
end
