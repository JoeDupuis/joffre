class Screenshot::Shrinker < PhotoCell
  operation "photos.shrink"

  def self.shrink(bytes)
    process(bytes)
  end
end
