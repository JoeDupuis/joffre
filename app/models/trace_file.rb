class TraceFile
  NAME = /\A\d{4}-\d\d-\d\dT\d{4}\.jsonl\z/
  KEPT = 30.days
  STILL_WRITING = 1.minute

  attr_reader :path

  class << self
    def all
      Tracing.directory.glob("*.jsonl").select { |path| path.basename.to_s.match?(NAME) }.sort.map { |path| new(path) }
    end

    def find(name)
      all.find { |file| file.name == name } || raise(ActiveRecord::RecordNotFound)
    end

    def ship_finished
      finished = all.select(&:finished?)
      finished.each(&:ship!) if TraceBucket.enabled?
      finished.select(&:expired?).each(&:delete)
    end
  end

  def initialize(path)
    @path = path
  end

  def name
    path.basename.to_s
  end

  def read
    path.binread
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
    "#{TraceBucket.folder(day)}#{name.from(11)}.gz"
  end

  def ship!
    TraceBucket.put(key, ActiveSupport::Gzip.compress(read))
    delete
  rescue Errno::ENOENT
    nil
  end

  def delete
    path.delete if path.exist?
  end
end
