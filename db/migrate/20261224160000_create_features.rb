class CreateFeatures < ActiveRecord::Migration[8.1]
  class Feature < ActiveRecord::Base
  end

  def change
    create_table :features do |t|
      t.string :name, null: false, index: { unique: true }
      t.boolean :everyone, default: false, null: false
      t.date :ends_on

      t.timestamps
    end

    reversible do |direction|
      direction.up do
        Feature.create!(name: "glasses_cards", everyone: true)
        Feature.create!(name: "christmas_hats", everyone: true, ends_on: "2027-01-06")
      end
    end
  end
end
