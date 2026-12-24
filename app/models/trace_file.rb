class TraceFile
  NAME = /\A\d{4}-\d\d-\d\dT\d{4}\.jsonl\z/
  KEPT = 30.days
  MOST_KEPT = 500.megabytes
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
      size = 0
      all.reverse_each do |file|
        size += file.size
        file.delete if file.expired? || size > MOST_KEPT
      end
    end
  end

  def initialize(path)
    @path = path
  end

  def name
    path.basename.to_s
  end

  def size
    path.exist? ? path.size : 0
  end

  def day
    name.first(10)
  end

  def started_at
    Time.strptime("#{name.delete_suffix(".jsonl")} UTC", "%Y-%m-%dT%H%M %Z")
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
    delete
  rescue Errno::ENOENT
    nil
  end

  def delete
    path.delete if path.exist?
  end
end
