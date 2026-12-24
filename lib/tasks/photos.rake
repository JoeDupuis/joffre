namespace :photos do
  desc "Check that photos can be squared outside the app"
  task check: :environment do
    abort "The photo cell refused a good picture" unless Photo::Squarer.square(Rails.public_path.join("icon.png").binread)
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
