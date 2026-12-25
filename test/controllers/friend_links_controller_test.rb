require "test_helper"

class FriendLinksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @owner = users(:no_friends)
    @visitor = users(:stranger_one)
    @link = join_friend_path(@owner.friend_link_token!)
  end

  test "opening the link makes both players friends" do
    sign_in_as(@visitor)
    get @link

    assert_redirected_to friendships_path
    assert_equal "You are now friends with #{@owner.name}", flash[:notice]
    assert_equal [ @owner ], @visitor.all_friends
    assert_equal [ @visitor ], @owner.all_friends

    assert_no_difference("Friendship.count") { get @link }
    assert_match "already friends", flash[:notice]
  end

  test "a request waiting either way is accepted" do
    [ [ @owner, @visitor ], [ @visitor, @owner ] ].each do |user, friend|
      Friendship.destroy_all
      Friendship.create!(user:, friend:)
      sign_in_as(@visitor)
      get @link

      assert_equal 2, Friendship.accepted.count
      assert_empty Friendship.pending
    end
  end

  test "a new player becomes a friend right after signing up" do
    get @link
    assert_response :success
    assert_select "h1", "Sign in"
    assert_select ".join-hint", "#{@owner.name} wants to play Joffre with you"

    perform_enqueued_jobs { post sign_in_request_path, params: { email_address: "new@example.com", email_kind: "link" } }
    token = ActionMailer::Base.deliveries.last.text_part.decoded[/token=(\w+)/, 1]
    post sign_in_path, params: { token:, name: "Newcomer" }
    assert_redirected_to @link
    follow_redirect!

    assert_equal [ "Newcomer" ], @owner.all_friends.map(&:name)
  end

  test "looking at the link signed out changes nothing and shows a preview in the sender's language" do
    @owner.update!(locale: "fr")
    assert_no_difference("Friendship.count") { get @link }

    assert_select "meta[property='og:title'][content=?]", "#{@owner.name} veut jouer au Joffre avec vous"
    assert_select "meta[property='og:image'][content^='http://www.example.com/hat']"
    assert_select "h1", "Sign in"
  end

  test "your own link adds nobody" do
    sign_in_as(@owner)
    assert_no_difference("Friendship.count") { get @link }
    assert_match "your own link", flash[:notice]
  end

  test "blocks win over the link" do
    sign_in_as(@visitor)
    silence = @visitor.silence!(@owner, blocked: true)
    assert_no_difference("Friendship.count") { get @link }
    assert_redirected_to person_path(@owner)

    silence.destroy!
    @owner.silence!(@visitor, blocked: true)
    assert_no_difference("Friendship.count") { get @link }
    assert_match "no longer works", flash[:alert]
  end

  test "a suspended player's link and an unknown link don't work" do
    @owner.update!(suspended_at: Time.current)
    [ @link, join_friend_path("nope") ].each do |link|
      reset!
      get link
      assert_redirected_to new_session_path(back: link)

      sign_in_as(@visitor)
      assert_no_difference("Friendship.count") { get link }
      assert_match "no longer works", flash[:alert]
    end
  end

  test "a new link replaces the old one" do
    sign_in_as(@owner)
    get friendships_path
    assert_select ".share-game input.link[value=?]", "http://www.example.com#{@link}"

    patch friend_link_path
    assert_redirected_to friendships_path
    assert_nil User.with_friend_link(@link.split("/").last)
    assert_equal @owner, User.with_friend_link(@owner.reload.friend_link_token)
  end

  test "someone you removed can't come back with the old link" do
    @owner.befriend!(@visitor)
    sign_in_as(@owner)
    delete friendship_path(Friendship.involving(@owner).first)

    sign_in_as(@visitor)
    assert_no_difference("Friendship.count") { get @link }
    assert_match "no longer works", flash[:alert]
  end

  test "the sign in page speaks the visitor's language" do
    [ @link, join_game_path(games(:one).game_code) ].each do |link|
      get link, headers: { "Accept-Language" => "fr" }
      assert_select "html[lang=fr]"
      assert_select "h1", I18n.t("sessions.new.title", locale: :fr)
    end
  end

  test "iMessage can read the preview" do
    agent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_11_1) AppleWebKit/601.2.4 (KHTML, like Gecko) Version/9.0.1 Safari/601.2.4 facebookexternalhit/1.1 Facebot Twitterbot/1.0"
    [ @link, join_game_path(games(:one).game_code) ].each do |link|
      get link, headers: { "User-Agent" => agent }
      assert_response :success
      assert_select "meta[property='og:title']"
      assert_select "meta[name=robots][content=noindex]"
    end
  end

  test "the phone apps open friend links" do
    assert File.fnmatch(IphoneApp::PATHS.first, @link)
    assert @link.start_with?("/join/")
  end
end
