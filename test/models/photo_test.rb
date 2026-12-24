require "test_helper"

class PhotoTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { @user = users(:one) }

  test "keeps the picture" do
    assert Photo.take(@user, picture_upload)
    assert @user.photo.own?
    assert @user.photo.image
    assert @user.reload.photo_key
  end

  test "refuses anything that is not a reasonable picture" do
    assert_not Photo.take(@user, "photo")
    assert_not Photo.take(@user, nil)
    assert_not Photo.take(@user, picture_upload("<svg></svg>"))
    assert_not Photo.take(@user, picture_upload("0" * (Photo::UPLOAD_LIMIT + 1)))
    assert_nil @user.reload.photo
  end

  test "looks on gravatar without sending the address itself" do
    with_gravatar(picture) do |paths|
      Photo.look_up(@user)
      assert_equal [ "/avatar/#{Digest::SHA256.hexdigest("one@example.com")}?s=256&d=404&r=g" ], paths
    end

    assert @user.photo.gravatar?
    assert @user.photo_key
  end

  test "remembers that gravatar has nothing" do
    with_gravatar(nil) { Photo.look_up(@user) }

    assert @user.photo.gravatar?
    assert_nil @user.photo_key
    assert_not_includes Photo.users_to_look_up, @user

    travel 2.months
    assert_includes Photo.users_to_look_up, @user
  end

  test "keeps the same address for an unchanged gravatar" do
    with_gravatar(picture) do
      Photo.look_up(@user)
      assert_no_changes(-> { @user.reload.photo_key }) { Photo.look_up(@user) }
    end
  end

  test "gravatar never replaces a player's own choice" do
    with_gravatar(picture(color: [ 0, 0, 200 ])) do |paths|
      Photo.take(@user, picture_upload)
      assert_no_changes(-> { @user.reload.photo_key }) { Photo.look_up(@user) }

      Photo.remove(@user)
      Photo.look_up(@user)
      assert_nil @user.reload.photo_key
      assert_empty paths
    end
    travel 2.months
    assert_not_includes Photo.users_to_look_up, @user
  end

  test "a photo added during the lookup wins" do
    with_gravatar(picture) do
      ask = Gravatar.method(:ask)
      user = @user
      upload = picture_upload(picture(color: [ 0, 200, 0 ]))
      Gravatar.define_singleton_method(:ask) { |path| Photo.take(User.find(user.id), upload); ask.call(path) }
      Photo.look_up(@user)
    end

    assert @user.reload.photo.own?
  end

  test "new and changed addresses are looked up, bots are not" do
    assert_no_enqueued_jobs(only: GravatarJob) { User.create!(name: "Off", email_address: "off@example.com") }

    with_gravatar(nil) do
      assert_enqueued_jobs(1, only: GravatarJob) { User.create!(name: "New", email_address: "new@example.com") }
      assert_enqueued_jobs(1, only: GravatarJob) { @user.update!(email_address: "other@example.com") }
      assert_no_enqueued_jobs(only: GravatarJob) do
        @user.update!(name: "Renamed")
        User.create!(name: "Robot", email_address: "robot@bots.invalid", bot: true)
      end
    end
  end

  test "a changed address drops the old gravatar even when gravatar is down" do
    with_gravatar(picture) { Photo.look_up(@user) }
    @user.update!(email_address: "other@example.com")

    assert_nil @user.reload.photo_key
    assert_nil @user.photo.image
    assert_includes Photo.users_to_look_up, @user
  end

  test "a changed address keeps the player's own photo" do
    Photo.take(@user, picture_upload)
    assert_no_changes(-> { @user.reload.photo_key }) { @user.update!(email_address: "other@example.com") }
  end

  test "an outage is tried again later" do
    with_gravatar(Net::OpenTimeout.new) do
      assert_enqueued_with(job: GravatarJob) { GravatarJob.perform_now(@user) }
    end
    assert_nil @user.reload.photo
  end

  test "a gravatar is looked up again when it could not be squared" do
    with_gravatar(picture) do
      with_broken_cell do
        assert_enqueued_with(job: GravatarJob) { GravatarJob.perform_now(@user) }
      end
    end
    assert_nil @user.reload.photo
  end

  test "a broken cell keeps the photo already there" do
    Photo.take(@user, picture_upload)
    assert_no_changes(-> { @user.reload.photo_key }) do
      [ HotCell::TransientFailure.new("down"), HotCell::CellNotConfigured.new("off"), Errno::EPERM.new ].each do |failure|
        with_broken_cell(failure) do
          assert_raises(Photo::Squarer::Unavailable) { Photo.take(@user, picture_upload(picture(color: [ 0, 0, 200 ]))) }
        end
      end
    end
  end

  test "the photo goes away with the account" do
    user = User.create!(name: "Leaving", email_address: "leaving@example.com")
    Photo.take(user, picture_upload)
    assert_difference("Photo.count", -1) { user.destroy! }
  end
end
