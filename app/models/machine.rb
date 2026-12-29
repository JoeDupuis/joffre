class Machine
  def initialize(root: "/proc", storage: Rails.root.join("storage"))
    @root = Pathname(root)
    @storage = Pathname(storage)
  end

  def counters
    { **cpu, **drive, stuck_us: stuck }.compact
  end

  def memory
    sizes = lines("meminfo").to_h { |line| line.split(":", 2) }.transform_values(&:to_i)
    100 - 100 * sizes["MemAvailable"].fdiv(sizes["MemTotal"]) if sizes["MemTotal"] && sizes["MemAvailable"]
  end

  def drive_full
    used, free = IO.popen([ "df", "-P", @storage.to_s ], err: File::NULL, &:readlines).last.to_s.split.values_at(2, 3).map(&:to_i)
    100 * used.fdiv(used + free) if (used + free).positive?
  rescue SystemCallError
    nil
  end

  private

  def cpu
    user, nice, system, idle, waiting, *others = lines("stat").first.to_s.split.drop(1).first(8).map(&:to_i)
    return {} unless waiting

    busy = [ user, nice, system, *others ].sum
    { cpu_busy: busy, cpu_total: busy + idle + waiting }
  end

  def drive
    return {} unless @storage.exist?

    device = @storage.stat
    fields = lines("diskstats").map(&:split).find { |line| line.first(2).map(&:to_i) == [ device.dev_major, device.dev_minor ] }
    fields ? { writes: fields[7].to_i, write_ms: fields[10].to_i } : {}
  end

  def stuck
    lines("pressure/io").first.to_s[/total=(\d+)/, 1]&.to_i
  end

  def lines(name)
    @root.join(name).readlines(chomp: true)
  rescue SystemCallError
    []
  end
end
