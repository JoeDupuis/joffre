module Tracing
  module Log
    MINUTES = 5
    SIZE_LIMIT = 20.megabytes
    BROWSER_LIMIT = 5.megabytes

    def self.write(row)
      limit = row[:kind] == "browser" ? BROWSER_LIMIT : SIZE_LIMIT
      line = "#{row.to_json}\n"
      Tracing.directory.mkpath
      Tracing.directory.join(name_at(Time.now)).open("a", 0o600) do |file|
        file.syswrite(line) if file.size < limit
      end
    end

    def self.name_at(time)
      time.utc.then { |utc| utc.strftime("%Y-%m-%dT%H#{format("%02d", utc.min / MINUTES * MINUTES)}.jsonl") }
    end
  end
end
