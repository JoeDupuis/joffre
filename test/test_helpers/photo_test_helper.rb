module PhotoTestHelper
  def picture(width: 600, height: 400, color: [ 200, 40, 40 ], format: ".png")
    require "vips"
    Vips::Image.black(width, height, bands: 3).linear(1, color).cast(:uchar).copy(interpretation: :srgb).write_to_buffer(format)
  end

  def picture_upload(bytes = picture)
    Rack::Test::UploadedFile.new(StringIO.new(bytes), "image/png", original_filename: "me.png")
  end

  def with_gravatar(answer)
    paths = []
    original_ask = Gravatar.method(:ask)
    Rails.configuration.x.gravatar = true
    Gravatar.define_singleton_method(:ask) do |path|
      paths << path
      raise answer if answer.is_a?(Exception)
      response = answer ? Net::HTTPOK.new("1.1", "200", "OK") : Net::HTTPNotFound.new("1.1", "404", "Not Found")
      response.define_singleton_method(:body) { answer }
      response
    end
    yield paths
  ensure
    Rails.configuration.x.gravatar = false
    Gravatar.define_singleton_method(:ask, original_ask)
  end
end
