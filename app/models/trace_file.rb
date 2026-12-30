class TraceFile
  NAME = /\A\d{4}-\d\d-\d\dT\d{4}(?:-(?<part>visitors|logs|errors|hands))?\.jsonl\z/
  KEPT = 30.days
  MOST_KEPT = { nil => 500.megabytes, "visitors" => 100.megabytes, "logs" => 200.megabytes, "errors" => 100.megabytes, "hands" => 100.megabytes }.freeze
  KEPT_TO_COUNT = 1.hour
  SENT_AT_ONCE = 100
  STILL_WRITING = 1.minute

  attr_reader :path

  class << self
    def all
      Tracing.directory.glob("*.jsonl").select { |path| path.basename.to_s.match?(NAME) }.sort.map { |path| new(path) }
    end

    def ship_finished
      finished = all.select(&:finished?).first(SENT_AT_ONCE)
      finished.each(&:ship!) if TraceBucket.enabled?
    ensure
      prune
    end

    def prune
      all.group_by(&:part).each do |part, files|
        room = MOST_KEPT.fetch(part)
        files.reverse_each do |file|
          room -= file.size
          file.delete if file.expired? || room.negative?
        end
      end
    end
  end

  def initialize(path)
    @path = path
  end

  def name
    path.basename.to_s
  end

  def part
    name[NAME, "part"]
  end

  def size
    path.exist? ? path.size : 0
  end

  def day
    name.first(10)
  end

  def started_at
    Time.strptime("#{name.first(15)} UTC", "%Y-%m-%dT%H%M %Z")
  end

  def finished?
    started_at + Tracing::Log::MINUTES.minutes + STILL_WRITING < Time.current
  end

  def expired?
    started_at < KEPT.ago
  end

  def key
    "raw/#{day}/#{name.from(11)}.gz"
  end

  def ship!
    TraceBucket.put(key, ActiveSupport::Gzip.compress(path.binread))
    delete if part || Rails.error.handle { Trip.take(path) || true } || started_at < KEPT_TO_COUNT.ago
  rescue Errno::ENOENT
    nil
  end

  def delete
    path.delete if path.exist?
  end
end
