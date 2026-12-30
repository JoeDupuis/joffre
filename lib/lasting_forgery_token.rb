class LastingForgeryToken
  COOKIE = :forgery_token

  def initialize(session_store = ActionController::RequestForgeryProtection::SessionStore.new)
    @session_store = session_store
  end

  def fetch(request)
    request.cookie_jar.encrypted[COOKIE].presence || @session_store.fetch(request)
  end

  def store(request, token)
    request.cookie_jar.encrypted.permanent[COOKIE] = { value: token, httponly: true, same_site: :lax }
  end

  def reset(request)
    request.cookie_jar.delete(COOKIE)
    @session_store.reset(request)
  end
end
