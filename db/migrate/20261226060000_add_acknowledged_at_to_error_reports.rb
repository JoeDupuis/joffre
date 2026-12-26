class AddAcknowledgedAtToErrorReports < ActiveRecord::Migration[8.1]
  def change
    add_column :error_reports, :acknowledged_at, :datetime
  end
end
