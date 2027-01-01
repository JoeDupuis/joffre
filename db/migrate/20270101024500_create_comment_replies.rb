class CreateCommentReplies < ActiveRecord::Migration[8.1]
  def change
    create_table :comment_replies do |t|
      t.references :error_report, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :author, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.text :body, null: false
      t.timestamps
    end
  end
end
