class GravatarJob < ApplicationJob
  queue_as :default
  retry_on Gravatar::Unavailable, Photo::Squarer::Unavailable, wait: :polynomially_longer, attempts: 5 do |_job, error|
    Rails.error.report(error, handled: true)
  end
  discard_on ActiveJob::DeserializationError

  def perform(user)
    Photo.look_up(user)
  end
end
