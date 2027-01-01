class Screenshot < ApplicationRecord
  UPLOAD_LIMIT = 10.megabytes

  belongs_to :error_event
  belongs_to :user

  validates :image, presence: true

  def self.from(user, upload)
    return unless upload.respond_to?(:read) && upload.size <= UPLOAD_LIMIT

    image = Shrinker.shrink(upload.read)
    new(user:, image:) if image
  end
end
