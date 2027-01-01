class PhotoCell < HotCell::Client
  class Unavailable < StandardError; end

  hotcell "photos"

  class << self
    private

    def process(bytes)
      Tempfile.create("photo", binmode: true) do |source|
        source.write(bytes)
        source.flush

        Tempfile.create("processed", binmode: true) do |processed|
          File.open(source.path, "rb") do |input|
            File.open(processed.path, "wb") { |output| perform_in_hotcell(input, output) }
          end
          processed.read
        end
      end
    rescue HotCell::PermanentFailure
      nil
    rescue HotCell::TransientFailure, HotCell::CellNotConfigured, SystemCallError => error
      raise Unavailable, error.message
    end
  end
end
