class AddScreenCodeToErrorEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :error_events, :screen_code, :string
  end
end
