require "test_helper"

class AddAndroidTestersJobTest < ActiveJob::TestCase
  setup do
    Feature.named("android_test").switch(true)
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

  test "people wait quietly while the test is closed, then are all asked for at once" do
    Feature.named("android_test").switch(false)
    testers = %i[one two].map { |name| AndroidTester.create!(user: users(name), email_address: "#{name}@gmail.com") }
    travel 5.days
    assert_no_error_reported { perform_enqueued_jobs { FindForgottenTestersJob.perform_now } }
    assert_empty @sent
    assert_not testers.first.add!("one@gmail.com")
    assert_not testers.first.reload.added?

    perform_enqueued_jobs { Feature.named("android_test").switch(true) }
    assert_equal [ [ "one@gmail.com", "two@gmail.com" ] ], @sent.map(&:sort)
  end

  test "the switch on for one player asks for and reports that player only" do
    feature = Feature.named("android_test")
    feature.switch(false)
    waiting = AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")
    perform_enqueued_jobs { feature.add([ users(:one) ]) }
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")

    perform_enqueued_jobs { AddAndroidTestersJob.perform_now }
    assert_equal [ [ "one@gmail.com" ] ], @sent
    assert_no_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { assert_not waiting.add!("two@gmail.com") }
    assert_nil waiting.reload.asked_at

    AndroidTester.find_by!(user: users(:one)).add!("one@gmail.com")
    travel 2.days
    assert_no_error_reported { perform_enqueued_jobs { FindForgottenTestersJob.perform_now } }
    assert_equal 1, @sent.size
  end

  test "opening the test doesn't report the people who waited for it" do
    Feature.named("android_test").switch(false)
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    travel 5.days
    perform_enqueued_jobs { Feature.named("android_test").switch(true) }
    assert_equal 1, @sent.size
    assert_no_error_reported { FindForgottenTestersJob.perform_now }
  end

  test "closing and opening again asks for the people still waiting" do
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")
    AddAndroidTestersJob.perform_now
    Feature.named("android_test").end_on(Date.yesterday)
    travel 11.minutes
    perform_enqueued_jobs { Feature.named("android_test").switch(true) }
    assert_equal 2, @sent.size
  end

  test "a long list goes in several runs" do
    25.times { |number| AndroidTester.create!(user: User.create!(name: "Tester #{number}", email_address: "tester#{number}@example.com"), email_address: "tester#{number}@gmail.com") }
    AndroidTester.create!(user: users(:one), email_address: "one@gmail.com")

    assert_enqueued_with(job: AddAndroidTestersJob) { AddAndroidTestersJob.perform_now }
    assert_equal [ 25 ], @sent.map(&:size)
    travel 11.minutes
    AddAndroidTestersJob.perform_now
    assert_equal [ "one@gmail.com" ], @sent.last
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
