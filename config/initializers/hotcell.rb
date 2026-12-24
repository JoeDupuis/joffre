HotCell.root = ENV["HOTCELL_ROOT"].presence || (Rails.root.join("tmp/hotcell").to_s if Rails.env.development?)
HotCell.group = ENV["HOTCELL_GROUP"].presence
HotCell.logger = Rails.logger
HotCell.register "photos", timeout: 15

Rails.application.config.after_initialize { HotCell.describe_cells } if ENV["HOTCELL_ROOT"].present?
