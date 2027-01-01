require "chunky_png"

module PhotoTestHelper
  module PretendCell
    mattr_accessor :failure

    def perform_in_hotcell(input, output, payload = {})
      raise failure if failure

      bytes = input.read
      raise HotCell::PermanentFailure, "unreadable" unless bytes.start_with?("\x89PNG".b, "\xFF\xD8".b)

      output.write(bytes)
    end
  end

  def self.included(_)
    PhotoCell.singleton_class.prepend(PretendCell) if ENV["HOTCELL_ROOT"].blank?
  end

  def picture(width: 60, height: 40, color: [ 200, 40, 40 ])
    ChunkyPNG::Image.new(width, height, ChunkyPNG::Color.rgb(*color)).to_blob
  end

  def with_broken_cell(failure = HotCell::TransientFailure.new("down"))
    PretendCell.failure = failure
    yield
  ensure
    PretendCell.failure = nil
  end

  def picture_upload(bytes = picture)
    Rack::Test::UploadedFile.new(StringIO.new(bytes), "image/png", original_filename: "me.png")
  end

  def jpeg_size(bytes)
    assert bytes.start_with?("\xFF\xD8".b)
    bytes.match(/\xFF[\xC0\xC2]..\x08(..)(..)/mn).captures.map { |size| size.unpack1("n") }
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
