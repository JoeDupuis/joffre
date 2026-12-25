require "test_helper"

class PhotosControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "adding, seeing and removing a photo" do
    post photo_path, params: { photo: picture_upload }
    assert_redirected_to settings_path
    follow_redirect!
    path = player_photo_path(@user.reload.photo_key)
    assert_select ".photo-picker img.photo[src='#{path}']:not([hidden])"

    get path
    assert_equal "image/jpeg", response.media_type
    assert_equal "max-age=31556952, private, immutable", response.headers["cache-control"]

    delete photo_path
    follow_redirect!
    assert_select ".photo-picker img.photo[hidden]:not([src])"
    get path
    assert_response :not_found
  end

  test "refuses a file that is not a picture" do
    post photo_path, params: { photo: picture_upload("nope") }
    assert_redirected_to settings_path
    assert_match "couldn't use", flash[:alert]
  end

  test "says to try later when photos cannot be handled" do
    with_broken_cell { post photo_path, params: { photo: picture_upload } }
    assert_redirected_to settings_path
    assert_match "try again later", flash[:alert]
  end

  test "someone can sign up while photos cannot be handled" do
    with_broken_cell { sign_up photo: picture_upload }

    assert_redirected_to root_url
    assert_match "try again later", flash[:alert]
    assert_equal 1, User.find_by(name: "Fresh").sessions.count
  end

  test "only signed in people see photos" do
    Photo.take(@user, picture_upload)
    delete session_path

    get player_photo_path(@user.photo_key)
    assert_response :unauthorized
    get settings_path
    assert_redirected_to new_session_path(back: settings_path)
  end

  test "the waiting room shows photos and keeps initials for everyone else" do
    game = games(:one)
    Photo.take(@user, picture_upload)
    get game_url(game)

    assert_select ".avatar", game.players.count
    assert_select ".avatar img.photo", 1
  end

  test "settings say when the photo came from gravatar" do
    with_gravatar(picture) { Photo.look_up(@user) }
    get settings_path
    assert_select ".hint", /We found this photo on Gravatar/
  end

  test "a new player can sign up with a photo" do
    sign_up photo: picture_upload

    assert_redirected_to root_url
    assert User.find_by(name: "Fresh").photo.own?
  end

  test "a bad photo does not stop someone from signing up" do
    sign_up photo: picture_upload("nope")

    assert_redirected_to root_url
    assert_match "couldn't use", flash[:alert]
    assert_nil User.find_by(name: "Fresh").photo_key
  end

  test "a photo that breaks while saving does not stop someone from signing up" do
    original = Photo.method(:take)
    Photo.define_singleton_method(:take) { |*| raise ActiveRecord::StatementTimeout }
    sign_up photo: picture_upload

    assert_redirected_to root_url
    assert_equal 1, User.find_by(name: "Fresh").sessions.count
  ensure
    Photo.define_singleton_method(:take, original)
  end

  private

  def sign_up(**params)
    delete session_path
    perform_enqueued_jobs { SignInLink.send_to("fresh@example.com", email: "link") }
    token = ActionMailer::Base.deliveries.last.text_part.decoded[/token=(\w+)/, 1]
    post sign_in_path, params: { token:, name: "Fresh", **params }
  end
end
