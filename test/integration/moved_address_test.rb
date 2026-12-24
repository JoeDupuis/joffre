require "test_helper"

class MovedAddressTest < ActionDispatch::IntegrationTest
  NEW = "joffre.ca"
  OLD = "joffre.dupuis.io"
  PAGE = { "Sec-Fetch-Mode" => "navigate" }.freeze
  PHONE = "Mozilla/5.0 (Linux; Android 16; Pixel 9; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/140.0.0.0 Mobile Safari/537.36"

  setup do
    Rails.configuration.x.host = NEW
    Rails.configuration.x.old_host = OLD
    https!
    host! OLD
  end

  teardown do
    Rails.configuration.x.host = nil
    Rails.configuration.x.old_host = nil
  end

  test "links to the old address open the same page at the new one" do
    get "/sign-in?token=abc", headers: PAGE
    assert_redirected_to "https://joffre.ca/sign-in?token=abc"
    assert_equal "no-store", response.headers["Cache-Control"]

    get "/join/ABC123"
    assert_redirected_to "https://joffre.ca/join/ABC123"
  end

  test "someone signed in stays signed in on the page they asked for" do
    sign_in_as(users(:one))
    session = users(:one).sessions.sole

    get games_path, headers: PAGE
    follow_redirect!
    assert_equal NEW, host
    assert_redirected_to games_path
    follow_redirect!

    assert_response :success
    assert_select ".flash-alert", /moved to joffre.ca/
    assert_equal [ session ], users(:one).sessions.to_a
  end

  test "asks again about the passkey of a device that had one, once" do
    sign_in_as(users(:one))
    create_passkey(passkey_client(origin: "https://#{OLD}"))
    assert_equal OLD, users(:one).passkeys.sole.host

    get games_path, headers: PAGE
    follow_redirect!
    assert_redirected_to new_passkey_path(offer: 1)
    follow_redirect!
    assert_select "a[href=?]", games_path

    create_passkey(passkey_client(origin: "https://#{NEW}"))
    assert_response :created
    get edit_account_path
    assert_select ".passkey-panel .passkey", 2
  end

  test "an arrival link stops working after a minute and never signs someone else in" do
    sign_in_as(users(:one))
    get games_path, headers: PAGE
    arrival = response.location

    travel 2.minutes
    get arrival
    assert_redirected_to root_path
    travel_back

    host! NEW
    post session_path, params: { email_address: "two@example.com", password: "password" }
    get arrival
    assert_redirected_to games_path
    get edit_account_path
    assert_select "input[value='two@example.com']"
  end

  test "an arrival link works once" do
    cache, Rails.cache = Rails.cache, ActiveSupport::Cache::MemoryStore.new
    arrival = Arrival.find(Arrival.issue(users(:one).sessions.create!, path: "/games"))

    assert arrival.use_up
    assert_not arrival.use_up
  ensure
    Rails.cache = cache
  end

  test "an open game, forms, files and the Android app stay on the old address" do
    sign_in_as(users(:one))

    get games_path, headers: { "Sec-Fetch-Mode" => "cors" }
    assert_response :success
    get games_path, headers: PAGE.merge("User-Agent" => PHONE)
    assert_response :success
    get "/.well-known/assetlinks.json", headers: PAGE
    assert_response :success
    get pwa_service_worker_path(format: :js)
    assert_response :success
    get pwa_manifest_path(format: :json)
    assert_response :success
    get "/up", headers: PAGE
    assert_response :success
  end

  test "the new address never sends anyone away" do
    host! NEW
    get new_session_path, headers: PAGE
    assert_response :success
  end
end
