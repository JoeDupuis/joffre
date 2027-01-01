require "test_helper"

class PasskeysControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "needs a signed in player" do
    sign_out

    get new_passkey_path
    assert_redirected_to new_session_path(back: new_passkey_path)
    [ options_passkeys_path, passkeys_path ].each do |path|
      post path, as: :json
      assert_response :unauthorized
      assert_equal new_session_path, response.parsed_body["location"]
    end
    post session_path, params: { email_address: @user.email_address, password: "password" }
    assert_redirected_to new_passkey_url
  end

  test "asks for a passkey the device can find by itself" do
    post options_passkeys_path, as: :json

    options = response.parsed_body
    assert_equal "www.example.com", options.dig("rp", "id")
    assert_equal @user.reload.passkey_handle, options.dig("user", "id")
    assert_equal "required", options.dig("authenticatorSelection", "residentKey")
    assert_equal "required", options.dig("authenticatorSelection", "userVerification")
  end

  test "saves a passkey and leaves it out of the next request" do
    client = passkey_client
    assert_difference -> { @user.passkeys.count }, 1 do
      create_passkey(client)
    end

    assert_response :created
    assert_equal root_path, response.parsed_body["location"]
    post options_passkeys_path, as: :json
    assert_equal [ @user.passkeys.first.external_id ], response.parsed_body["excludeCredentials"].pluck("id")
  end

  test "saves a passkey when another answer puts the session back as it was" do
    get new_passkey_path
    session_name = Rails.application.config.session_options[:key]
    before = cookies[session_name]
    assert before.present?
    post options_passkeys_path, as: :json
    challenge = response.parsed_body["challenge"]
    cookies[session_name] = before

    post passkeys_path, params: { credential: passkey_client.create(challenge:, user_verified: true) }, as: :json
    assert_response :created
  end

  test "refuses a passkey made without a screen lock, for another site or for another challenge" do
    assert_no_difference -> { Passkey.count } do
      create_passkey(passkey_client, user_verified: false)
      assert_response :unprocessable_entity
      create_passkey(passkey_client(origin: "http://evil.example"))
      assert_response :unprocessable_entity
      create_passkey(passkey_client, challenge: WebAuthn.configuration.encoder.encode("x" * 32))
      assert_response :unprocessable_entity
    end
  end

  test "refuses a malformed passkey" do
    [ {}, { credential: "nope" }, { credential: { id: "a", rawId: "a", type: "public-key", response: { clientDataJSON: "a" } } } ].each do |params|
      post options_passkeys_path, as: :json
      post passkeys_path, params:, as: :json
      assert_response :unprocessable_entity
    end
  end

  test "removes only your own passkeys" do
    mine = @user.passkeys.create!(external_id: "mine", public_key: "key", host: "www.example.com")
    other = users(:two).passkeys.create!(external_id: "other", public_key: "key", host: "www.example.com")

    delete passkey_path(mine)
    assert_redirected_to edit_account_path
    delete passkey_path(other)
    assert_response :not_found
    assert_equal [ other ], Passkey.all.to_a
  end

  test "removing the last passkey puts the password form back first" do
    create_passkey(passkey_client)
    delete passkey_path(@user.passkeys.first)
    delete session_path

    get new_session_path
    assert_select ".button.-large", 0
  end

  test "the account page lists passkeys by device" do
    @user.passkeys.create!(external_id: "mine", public_key: "key", host: "www.example.com", user_agent: "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X)")

    get edit_account_path
    assert_select ".passkey strong", "iPhone"
  end
end
