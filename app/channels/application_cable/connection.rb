module ApplicationCable
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    rescue_from StandardError do |error|
      Rails.error.report(error, handled: true, source: "ActionCable", context: { user: current_user })
    end

    def connect
      set_current_user || reject_unauthorized_connection
      @connected_at = Time.current
      @messages = Thread::Queue.new
      @unhandled = Concurrent::AtomicFixnum.new
      trace("connect")
    end

    def disconnect
      trace("disconnect", ms: ((Time.current - @connected_at) * 1000).round) if @connected_at
    end

    def receive(message)
      @messages << message
      send_async :dispatch_next_message if @unhandled.increment == 1
    end

    def handle_channel_command(payload)
      return if payload["command"] == "unsubscribe" && subscriptions.identifiers.exclude?(payload["identifier"])
      return confirm_again(payload["identifier"]) if payload["command"] == "subscribe" && confirmed?(payload["identifier"])

      super
    end

    private
      def confirmed?(identifier)
        subscriptions.send(:subscriptions)[identifier]&.send(:subscription_confirmation_sent?)
      end

      def confirm_again(identifier)
        transmit identifier: identifier, type: ActionCable::INTERNAL[:message_types][:confirmation]
      end

      def dispatch_next_message
        dispatch_websocket_message(@messages.pop)
      ensure
        send_async :dispatch_next_message if @unhandled.decrement.positive?
      end

      def trace(name, **fields)
        @trace_id ||= SecureRandom.uuid
        Tracing.note("cable", name, id: @trace_id, user: current_user.id, device: Device.new(Device.agent_of(request)).description, **fields)
      end

      def set_current_user
        if session = Session.find_by(id: cookies.signed[:session_id])
          self.current_user = session.user unless session.user.suspended?
        end
      end
  end
end
