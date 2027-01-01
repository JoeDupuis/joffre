require "vips"

class ShrinkScreenshot < HotCell::Operation
  WIDEST = 2_000
  KEPT_PIXELS = 8_000_000
  PIXEL_LIMIT = 50_000_000

  operation "photos.shrink"
  unreadable Vips::Error

  before_fork { Vips.block_untrusted(true) }

  before_worker_boot do
    Vips.concurrency_set 1
    Vips.cache_set_max 0
  end

  def perform(inputs, outputs)
    bytes = inputs.first.to_io.read
    header = Vips::Image.new_from_buffer(bytes, "")
    raise HotCell::UnreadableInput, "too many pixels" if header.width * header.height > PIXEL_LIMIT

    width, height = size_for(header)
    image = Vips::Image.thumbnail_buffer(bytes, width, height:, size: :down, export_profile: "srgb")
    image = image.flatten(background: 255) if image.has_alpha?
    outputs.first.to_io.write(image.jpegsave_buffer(Q: 85, strip: true))
    { width: image.width, height: image.height }
  end

  private

  def size_for(header)
    size = [ header.width, header.height ]
    size.reverse! if header.get_typeof("orientation").nonzero? && header.get("orientation") > 4
    scale = [ 1, WIDEST.fdiv(size.first), Math.sqrt(KEPT_PIXELS.fdiv(size.reduce(:*))) ].min
    size.map { |side| (side * scale).round.clamp(1..) }
  end
end
