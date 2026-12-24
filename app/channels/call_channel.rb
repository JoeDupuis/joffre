class CallChannel < ApplicationCable::Channel
  KINDS = %w[ ask here leave hello offer answer candidate ].freeze
  TAB = /\A[\w-]{1,40}\z/
  SIZE_LIMIT = 32.kilobytes

  def self.stream_name(game_id, tab = nil)
    [ "call", game_id, tab ].compact.join(":")
  end

  def self.remove(game_id, user_id)
    ActionCable.server.broadcast(stream_name(game_id), { kind: "removed", user: user_id })
  end

  def self.hush(game_id, user)
    ActionCable.server.broadcast(own_stream_name(game_id, user), { kind: "silenced", users: user.silenced_ids })
  end

  def self.own_stream_name(game_id, user)
    stream_name(game_id, "user-#{user.id}")
  end

  def subscribed
    return reject unless player && !player.game.public? && params[:tab].to_s.match?(TAB)

    stream_from self.class.stream_name(params[:game_id])
    stream_from self.class.stream_name(params[:game_id], tab)
    stream_from self.class.own_stream_name(params[:game_id], current_user)
  end

  def unsubscribed
    broadcast(kind: "away") if @in_call
  end

  def signal(data)
    return unless KINDS.include?(data["kind"]) && data.to_json.bytesize <= SIZE_LIMIT
    return stop_all_streams unless seat = player

    @in_call = true if data["kind"] == "here"
    @in_call = false if data["kind"] == "leave"
    broadcast(to: data["to"], **data.slice("kind", "link", "muted", "joined", "description", "candidate").symbolize_keys, player: seat.id, name: name_of(seat))
  end

  private

  def broadcast(to: nil, **message)
    ActionCable.server.broadcast(self.class.stream_name(params[:game_id], to), { from: tab, user: current_user.id, **message })
  end

  def tab
    "#{current_user.id}.#{params[:tab]}"
  end

  def player
    current_user.players.find_by(game_id: params[:game_id])
  end

  def name_of(seat)
    PlayerNames.new(seat.game.users.order("players.id").to_a).label(current_user)
  end
end
