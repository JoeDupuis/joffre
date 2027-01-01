namespace :photos do
  desc "Check that photos can be squared and screenshots shrunk outside the app"
  task check: :environment do
    picture = Rails.public_path.join("hat.png").binread
    abort "The photo cell refused a good picture" unless Photo::Squarer.square(picture) && Screenshot::Shrinker.shrink(picture)
    puts "The photo cell works"
  end

  desc "Look on Gravatar for everyone who is due, without waiting for the night"
  task look_up: :environment do
    next unless Gravatar.enabled?

    users = Photo.users_to_look_up.to_a
    users.each { |user| GravatarJob.perform_now(user) }
    checked = Photo.where(user: users)
    puts "Looked up #{users.size} players: #{checked.where.not(image: nil).count} photos found, #{users.size - checked.count} to try again"
  end
end
