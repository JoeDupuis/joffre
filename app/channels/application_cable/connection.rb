module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    rescue_from StandardError do |error|
      Rails.error.report(error, handled: true, source: "ActionCable", context: { user: current_user })
    end

    def connect
      set_current_user || reject_unauthorized_connection
      @connected_at = Time.current
      @leaving = Concurrent::Set.new
      trace("connect")
    end

    def disconnect
      trace("disconnect", ms: ((Time.current - @connected_at) * 1000).round) if @connected_at
    end

    def handle_channel_command(payload)
      return super unless payload["command"] == "unsubscribe"

      unsubscribe_once(payload["identifier"]) { super }
    end

    private
      def unsubscribe_once(identifier)
        return unless @leaving.add?(identifier)

        begin
          yield if subscriptions.identifiers.include?(identifier)
        ensure
          @leaving.delete(identifier)
        end
      end

      def trace(name, **fields)
        @trace_id ||= SecureRandom.uuid
        Tracing.note("cable", name, id: @trace_id, user: current_user.id, device: ErrorEvent.device_from(request.user_agent), **fields)
      end

      def set_current_user
        if session = Session.find_by(id: cookies.signed[:session_id])
          self.current_user = session.user unless session.user.suspended?
        end
      end
  end
end
