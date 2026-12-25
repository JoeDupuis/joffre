class AddEarlyNotice < ActiveRecord::Migration[8.1]
  class Feature < ActiveRecord::Base
  end

  def change
    add_column :users, :early_notice_closed_at, :datetime

    reversible do |direction|
      direction.up { Feature.create_with(everyone: true).find_or_create_by!(name: "early_notice") }
      direction.down { Feature.where(name: "early_notice").delete_all }
    end
  end
end
