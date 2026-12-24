module ApplicationCable
  class Channel < ActionCable::Channel::Base
    class_attribute :traced, default: true, instance_accessor: false, instance_predicate: false

    def perform_action(data)
      return super unless self.class.traced

      action = data["action"].to_s.then { |name| self.class.action_methods.include?(name) ? name : "unknown" }
      Tracing.record("cable", "#{self.class.name}##{action}", user: current_user.id, game: params[:game_id].to_s[/\A\d{1,18}\z/]&.to_i) { super }
    end
  end
end
