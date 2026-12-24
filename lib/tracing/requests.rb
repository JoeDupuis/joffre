module Tracing
  class Requests
    SKIPPED = %r{\A/(?:up|cable|traces)(?:[/.]|\z)}

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) if !Tracing.on? || env["PATH_INFO"].match?(SKIPPED)

      request = ActionDispatch::Request.new(env)
      Tracing.record("request", id: request.request_id) do |trace|
        status, headers, body = @app.call(env)
        Tracing.safely { describe(trace, request, status) }
        Tracing.safely { name_for_browser(headers, trace[:id]) }
        [ status, headers, body ]
      end
    end

    private

    def describe(trace, request, status)
      controller = request.controller_instance
      trace[:name] = controller ? "#{controller.class.name}##{controller.action_name}" : "no controller"
      trace[:status] = status
      trace[:method] = request.request_method
      trace[:path] = Redactor.clean(request.path).truncate(200)
      trace[:game] = request.path[ErrorEvent::GAME_PAGE, 1]&.to_i
      trace[:user] = Current.session&.user_id
      trace[:device] = ErrorEvent.device_from(request.user_agent)&.then { |device| Redactor.clean(device).truncate(100) }
      trace[:format] = request.format&.symbol
      trace[:prefetch] = true if request.headers["X-Sec-Purpose"] == "prefetch"
    end

    def name_for_browser(headers, id)
      return if headers["cache-control"].to_s.include?("public")

      headers["server-timing"] = [ headers["server-timing"].presence, %(trace;desc="#{id}") ].compact.join(", ")
    end
  end
end
