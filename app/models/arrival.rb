class Arrival
  LIFETIME = 1.minute

  attr_reader :id, :session, :path

  class << self
    def issue(session, path:, passkey: false)
      verifier.generate({ id: SecureRandom.uuid, session: session.id, path:, passkey: }, expires_in: LIFETIME)
    end

    def find(token)
      claims = verifier.verified(token.to_s) or return
      session = Session.find_by(id: claims["session"])
      new(claims["id"], session, claims["path"], claims["passkey"]) if session
    end

    private

    def verifier
      Rails.application.message_verifier("arrival")
    end
  end

  def initialize(id, session, path, passkey)
    @id = id
    @session = session
    @path = path
    @passkey = passkey
  end

  def use_up
    Rails.cache.write("arrival/#{id}", true, unless_exist: true, expires_in: LIFETIME * 2)
  end

  def passkey?
    @passkey
  end
end
