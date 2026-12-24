require "test_helper"
require "rake"

class PhotosTaskTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("photos:look_up")
    Rake::Task["photos:look_up"].reenable
  end

  test "finds photos for players who joined before there were any" do
    people = User.humans.count
    Photo.take(users(:two), picture_upload)

    with_gravatar(picture) do |paths|
      assert_output(/Looked up #{people - 1} players: #{people - 1} photos found, 0 to try again/) { Rake::Task["photos:look_up"].invoke }
      assert_equal people - 1, paths.size
    end
    assert users(:one).reload.photo.gravatar?
    assert users(:two).reload.photo.own?
  end

  test "tries again later when gravatar is down" do
    with_gravatar(Net::OpenTimeout.new) do
      assert_enqueued_jobs(User.humans.count, only: GravatarJob) do
        assert_output(/0 photos found, #{User.humans.count} to try again/) { Rake::Task["photos:look_up"].invoke }
      end
    end
  end
end
