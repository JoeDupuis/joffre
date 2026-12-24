class Photo < ApplicationRecord
  SIZE = 256
  UPLOAD_LIMIT = 5.megabytes
  PIXEL_LIMIT = 4_000_000
  CHECK_AGAIN_AFTER = 1.month

  belongs_to :user

  enum :source, { own: "own", gravatar: "gravatar", removed: "removed" }

  class << self
    def take(user, upload)
      return false unless upload.respond_to?(:read) && upload.size <= UPLOAD_LIMIT

      image = square(upload.read)
      return false unless image

      user.with_lock { save_for(user, source: :own, image:) }
      true
    end

    def remove(user)
      user.with_lock { save_for(user, source: :removed, image: nil) }
    end

    def look_up(user)
      return unless look_up?(user)

      email_address = user.email_address
      found = Gravatar.fetch(email_address)
      image = square(found) if found

      user.with_lock do
        save_for(user, source: :gravatar, image:) if user.email_address == email_address && look_up?(user)
      end
    end

    def forget_gravatar(user)
      return unless user.photo&.gravatar?

      user.with_lock do
        next unless user.photo&.gravatar?

        save_for(user, source: :gravatar, image: nil)
        user.photo.update!(checked_at: nil)
      end
    end

    def users_to_look_up
      User.humans.left_joins(:photo).merge(where(id: nil).or(gravatar.where(checked_at: [ nil, ...CHECK_AGAIN_AFTER.ago ])))
    end

    def square(bytes)
      require "vips"
      Vips.block_untrusted(true)
      header = Vips::Image.new_from_buffer(bytes, "")
      return if header.width * header.height > PIXEL_LIMIT

      image = Vips::Image.thumbnail_buffer(bytes, SIZE, height: SIZE, crop: :centre, export_profile: "srgb")
      image = image.flatten(background: 255) if image.has_alpha?
      image.jpegsave_buffer(Q: 85, strip: true)
    rescue Vips::Error
      nil
    end

    private

    def look_up?(user)
      !user.bot? && (user.photo.nil? || user.photo.gravatar?)
    end

    def save_for(user, source:, image:)
      photo = user.photo || user.build_photo
      changed = photo.image != image
      photo.update!(source:, image:, checked_at: Time.current)
      return unless changed

      user.update_columns(photo_key: (SecureRandom.base58(24) if image))
      user.games.pending.each(&:broadcast_refresh_later)
    end
  end
end
