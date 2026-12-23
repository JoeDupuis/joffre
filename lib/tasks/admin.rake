namespace :admin do
  desc "Let a user see error reports: bin/rails admin:grant EMAIL=someone@example.com"
  task grant: :environment do
    user = User.find_by!(email_address: ENV.fetch("EMAIL").strip.downcase)
    user.update!(admin: true)
    puts "#{user.name} is now an admin."
  end
end

desc "Back up the production database to storage/backups"
task backup: :environment do
  puts DatabaseBackup.create!.path
end
