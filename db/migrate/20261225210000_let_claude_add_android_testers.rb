class LetClaudeAddAndroidTesters < ActiveRecord::Migration[8.1]
  def change
    add_column :android_testers, :asked_at, :datetime

    create_table :tester_tasks do |t|
      t.text :sealed_key, null: false

      t.timestamps
    end
  end
end
