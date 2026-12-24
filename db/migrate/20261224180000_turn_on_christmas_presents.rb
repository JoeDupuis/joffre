class TurnOnChristmasPresents < ActiveRecord::Migration[8.1]
  class Feature < ActiveRecord::Base
  end

  def up
    Feature.create_with(everyone: true, ends_on: "2027-01-06").find_or_create_by!(name: "christmas_presents")
  end

  def down
    Feature.where(name: "christmas_presents").delete_all
  end
end
