module TurnstileTestHelper
  Answer = Struct.new(:code, :body)

  def with_turnstile(answer = { success: true })
    turnstile = Rails.configuration.x.turnstile
    original = [ turnstile.site_key, turnstile.secret_key ]
    turnstile.site_key = "test-site-key"
    turnstile.secret_key = "test-secret-key"
    tokens = []
    original_ask = HumanCheck.method(:ask)
    HumanCheck.define_singleton_method(:ask) do |token|
      tokens << token
      raise answer if answer.is_a?(Exception)
      answer.is_a?(Hash) ? Answer.new("200", answer.to_json) : answer
    end
    yield tokens
  ensure
    turnstile.site_key, turnstile.secret_key = original
    HumanCheck.define_singleton_method(:ask, original_ask)
  end
end
