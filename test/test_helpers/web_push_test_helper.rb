module WebPushTestHelper
  def with_vapid_keys
    vapid = Rails.configuration.x.vapid
    original = [ vapid.public_key, vapid.private_key ]
    key = WebPush.generate_key
    vapid.public_key = key.public_key
    vapid.private_key = key.private_key
    yield
  ensure
    vapid.public_key, vapid.private_key = original
  end

  def without_vapid_keys
    vapid = Rails.configuration.x.vapid
    original = [ vapid.public_key, vapid.private_key ]
    vapid.public_key = vapid.private_key = nil
    yield
  ensure
    vapid.public_key, vapid.private_key = original
  end

  def capture_web_pushes
    pushes = []
    original = WebPush.method(:payload_send)
    WebPush.define_singleton_method(:payload_send) { |**options| pushes << options }
    yield
    pushes
  ensure
    WebPush.define_singleton_method(:payload_send, original)
  end
end
