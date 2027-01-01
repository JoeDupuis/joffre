require "vips"

class ShrinkScreenshot < HotCell::Operation
  LONGEST_SIDE = 2_000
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

    image = Vips::Image.thumbnail_buffer(bytes, LONGEST_SIDE, height: LONGEST_SIDE, size: :down, export_profile: "srgb")
    image = image.flatten(background: 255) if image.has_alpha?
    outputs.first.to_io.write(image.jpegsave_buffer(Q: 85, strip: true))
    { width: image.width, height: image.height }
  end
end
