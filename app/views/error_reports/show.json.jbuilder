json.partial! "error_reports/error_report", error_report: @error_report
json.events @events do |event|
  json.extract! event, :id, :created_at, :message, :backtrace, :page, :user_agent, :screen, :screen_code, :release, :request_id, :steps
  json.player event.user && { id: event.user.id, name: event.user.name }
  json.game event.game && { id: event.game.id, name: event.game.name, status: event.game.status }
end
