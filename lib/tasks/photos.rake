namespace :photos do
  desc "Check that photos can be squared outside the app"
  task check: :environment do
    abort "The photo cell refused a good picture" unless Photo::Squarer.square(Rails.public_path.join("icon.png").binread)
    puts "The photo cell works"
  end
end
