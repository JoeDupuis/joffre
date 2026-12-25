class AddAndroidAppOpenedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :android_app_opened_at, :datetime
  end
end
