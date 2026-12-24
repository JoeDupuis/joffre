module Games
  class MessagesController < ApplicationController
    include GameScoped

    before_action :require_player
    rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :create, with: -> { refuse(t("rate_limited"), :too_many_requests) }

    def index
      render_talk
    end

    def create
      message = @game.messages.create_with(message_params).find_or_create_by(user: Current.user, token: params[:token].presence || SecureRandom.uuid)
      return refuse(message.errors.full_messages.to_sentence, :unprocessable_entity) unless message.persisted?

      Current.player.read_messages!(message.id)
      render_talk
    end

    private

    def render_talk
      @talk = TableTalk.new(@game, Current.player)
      @messages = @talk.messages_after(params[:after].to_i)
      render :index, layout: false
    end

    def refuse(text, status)
      render plain: text, status:
    end

    def require_player
      head :not_found unless Current.player
    end

    def message_params
      params.expect(message: [ :body, :phrase ])
    end
  end
end
