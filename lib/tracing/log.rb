module Tracing
  module Log
    MINUTES = 5
    SIZE_LIMIT = 50.megabytes

    def self.write(row)
      line = "#{row.to_json}\n"
      Tracing.directory.mkpath
      Tracing.directory.join(name_at(Time.now)).open("a") do |file|
        file.syswrite(line) if file.size < SIZE_LIMIT
      end
    end

    def self.name_at(time)
      time.utc.then { |utc| utc.strftime("%Y-%m-%dT%H#{format("%02d", utc.min / MINUTES * MINUTES)}.jsonl") }
    end
  end
end
