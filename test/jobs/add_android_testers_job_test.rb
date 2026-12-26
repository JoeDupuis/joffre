require "test_helper"

class AddAndroidTestersJobTest < ActiveJob::TestCase
  setup do
    @sent = sent = []
    Rails.configuration.x.android_tester_task_key = "sk-ant-key"
    @original = TesterTask.method(:start)
    TesterTask.define_singleton_method(:start) { |testers| sent << testers.map(&:email_address) }
  end

  teardown do
    Rails.configuration.x.android_tester_task_key = nil
    TesterTask.define_singleton_method(:start, @original)
  end

  test "a new address starts the task, once" do
    perform_enqueued_jobs { AndroidTester.create!(user: users(:one), email_address: "one@gmail.com") }
    assert_equal [ [ "one@gmail.com" ] ], @sent

    AddAndroidTestersJob.perform_now
    assert_equal 1, @sent.size
  end

  test "people who register close together wait for the run in progress" do
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    AddAndroidTestersJob.perform_now
    AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")

    assert_enqueued_with(job: AddAndroidTestersJob, at: AndroidTester.maximum(:asked_at) + AddAndroidTestersJob::SPACING) { AddAndroidTestersJob.perform_now }
    assert_equal 1, @sent.size
    travel 11.minutes
    AddAndroidTestersJob.perform_now
    assert_equal [ "two@gmail.com" ], @sent.last
  end

  test "asks again for someone who was missed, and never for someone added" do
    tester = AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    AddAndroidTestersJob.perform_now
    travel 4.hours
    AddAndroidTestersJob.perform_now
    assert_equal 2, @sent.size

    tester.reload.add!("one@gmail.com")
    travel 4.hours
    AddAndroidTestersJob.perform_now
    assert_equal 2, @sent.size
  end

  test "a changed address is asked for as a new one" do
    tester = AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    AddAndroidTestersJob.perform_now
    tester.reload.update!(email_address: "other@gmail.com")
    assert_nil tester.asked_at
  end

  test "someone still waiting is asked again without starting another run too soon" do
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    travel 2.days
    assert_error_reported(FindForgottenTestersJob::StillWaiting) { FindForgottenTestersJob.perform_now }
    assert_enqueued_with(job: AddAndroidTestersJob)
  end

  test "nothing happens without a key" do
    Rails.configuration.x.android_tester_task_key = nil
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    travel 2.days
    assert_no_error_reported { FindForgottenTestersJob.perform_now }
    AddAndroidTestersJob.perform_now
    assert_empty @sent
  end
end
