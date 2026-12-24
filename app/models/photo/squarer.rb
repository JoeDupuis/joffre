class Photo::Squarer < HotCell::Client
  class Unavailable < StandardError; end

  hotcell "photos"
  operation "photos.square"

  class << self
    def square(bytes)
      Tempfile.create("photo", binmode: true) do |source|
        source.write(bytes)
        source.flush

        Tempfile.create("squared", binmode: true) do |squared|
          File.open(source.path, "rb") do |input|
            File.open(squared.path, "wb") { |output| perform_in_hotcell(input, output) }
          end
          squared.read
        end
      end
    rescue HotCell::PermanentFailure
      nil
    rescue HotCell::TransientFailure, HotCell::CellNotConfigured, SystemCallError => error
      raise Unavailable, error.message
    end
  end
end
