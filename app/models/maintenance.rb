class Maintenance
  class << self
    attr_writer :file

    def file
      @file ||= Rails.root.join("storage/maintenance")
    end

    def on?
      file.exist?
    end

    def start!
      File.atomic_write(file) { |marker| marker.write(Time.current.utc.iso8601) } unless on?
    end

    def finish!
      return unless on?

      pause = Time.current - (Time.zone.parse(file.read) || Time.current)
      Game.transaction do
        Game.where(status: [ :bidding, :playing ]).where.not(turn_ends_at: nil).find_each { |game| game.push_back_turn!(pause) }
        file.delete
      end
      pause
    end
  end
end
