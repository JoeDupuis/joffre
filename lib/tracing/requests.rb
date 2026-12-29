module Tracing
  class Requests
    SKIPPED = %r{\A/(?:up|cable|traces)(?:[/.]|\z)}

    def initialize(app)
      @app = app
    end

    def call(env)
      return @app.call(env) if !Tracing.on? || env["PATH_INFO"].match?(SKIPPED)

      arrival = Tracing.safely { Arrival.of(env) } || {}
      request = ActionDispatch::Request.new(env)
      Tracing.record("request", id: request.request_id.to_s[ID] || SecureRandom.uuid, **arrival) do |trace|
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
      trace[:path] = request.route_uri_pattern&.delete_suffix("(.:format)") if controller
      trace[:game] = Tracing.game_in(request.path)
      trace[:user] = Current.session&.user_id
      trace[:device] = Device.new(Device.agent_of(request)).description
      trace[:format] = request.format&.symbol
      trace[:turbo] = request.headers["X-Turbo-Request-Id"].to_s[ID]
      trace[:prefetch] = true if request.headers["X-Sec-Purpose"] == "prefetch"
    end

    def name_for_browser(headers, id)
      return if headers["cache-control"].to_s.include?("public")

      headers["server-timing"] = [ headers["server-timing"].presence, %(trace;desc="#{id}") ].compact.join(", ")
    end
  end
end
