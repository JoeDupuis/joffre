class DropTesterTasks < ActiveRecord::Migration[8.1]
  def change
    drop_table :tester_tasks do |t|
      t.text :sealed_key, null: false

      t.timestamps
    end
  end
end
