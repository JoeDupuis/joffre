namespace :maintenance do
  desc "Remember when maintenance started, just before the app is stopped"
  task start: :environment do
    Maintenance.start!
    puts "Maintenance started at #{Maintenance.file.read}"
  end

  desc "Give players back the turn time that maintenance took, before the app starts"
  task finish: :environment do
    pause = Maintenance.finish!
    puts pause ? "Turns pushed back by #{pause.round} seconds" : "No maintenance to finish"
  end
end
