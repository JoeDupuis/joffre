json.extract! error_report, :id, :kind, :error_class, :message, :backtrace, :source, :occurrences, :created_at, :last_occurred_at, :acknowledged_at
json.players error_report.players.map { |user| { id: user.id, name: user.name } }
