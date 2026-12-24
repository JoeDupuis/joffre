class AddHostToPasskeys < ActiveRecord::Migration[8.1]
  def change
    add_column :passkeys, :host, :string, null: false, default: "joffre.dupuis.io"
    change_column_default :passkeys, :host, from: "joffre.dupuis.io", to: nil
  end
end
