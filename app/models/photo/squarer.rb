class Photo::Squarer < PhotoCell
  operation "photos.square"

  def self.square(bytes)
    process(bytes)
  end
end
