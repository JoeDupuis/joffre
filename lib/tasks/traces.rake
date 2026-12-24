namespace :traces do
  desc "Check that the app can write to the trace bucket"
  task check: :environment do
    abort "The trace bucket has no key" unless TraceBucket.enabled?
    TraceBucket.put("check", Time.current.utc.iso8601)
    puts "The trace bucket works"
  rescue TraceBucket::Unavailable => error
    abort error.message
  end
end
