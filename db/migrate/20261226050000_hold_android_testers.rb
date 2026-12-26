class HoldAndroidTesters < ActiveRecord::Migration[8.1]
  def up
    execute <<~SQL
      UPDATE android_testers SET added_at = NULL, asked_at = NULL
      WHERE user_id IN (SELECT id FROM users WHERE android_app_opened_at IS NULL)
    SQL
  end

  def down
  end
end
