require "application_system_test_case"

class CallTest < ApplicationSystemTestCase
  HEARS = "import('call').then(({ state }) => arguments[0](state().people.filter(({ connected }) => connected).length))"

  VOICE = <<~JS
    navigator.mediaDevices.getUserMedia = async () => {
      const context = new AudioContext()
      const voice = context.createOscillator()
      const microphone = context.createMediaStreamDestination()
      voice.connect(microphone)
      voice.start()
      return microphone.stream
    }
  JS

  setup do
    @game = games(:playing_game)
    @players = @game.ordered_players
    @you, @left, @partner = @players
    @players.each { |player| player.user.update!(password: "password") }
  end

  test "players join, mute and leave a call the whole table hears" do
    [ @you, @left, @partner ].each { |player| on(player) { open_game(player) } }

    on(@you) { join_call }
    on(@left) do
      assert_selector ".table-app.-call-on"
      join_call
    end
    on(@partner) do
      execute_script VOICE
      join_call
    end

    [ @you, @left, @partner ].each { |player| on(player) { assert_hears 2 } }

    on(@you) do
      assert_selector ".seat.-left[data-call]"
      assert_selector ".seat.-partner[data-call=talking]"
      assert_no_selector ".seat.-right[data-call]"
      find(".chat .close").click
      find(".mic-button", text: "Mic on").click
      assert_selector ".mic-button.-off", text: "Muted"
    end

    on(@partner) do
      assert_selector ".seat.-partner[data-call=off]"
      click_on "Leave"
      assert_no_selector ".mic-button"
    end

    on(@you) do
      assert_no_selector ".seat.-partner[data-call]"
      assert_hears 1
    end
  end

  test "a call goes on when the game starts" do
    @game.update_columns(status: Game.statuses[:pending])
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        click_on "Join"
        assert_button "Leave"
      end
    end
    on(@you) { assert_hears 1 }

    @game.update!(status: :playing)

    on(@you) do
      assert_selector ".table-app.-in-call"
      sleep 3.5
      assert_hears 1
      assert_selector ".seat.-left[data-call]"
    end
  end

  test "a call goes on in the games list and can be muted and left there" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end

    on(@you) do
      assert_no_selector ".call-bar"
      go_to_games
      within ".call-bar" do
        assert_text @game.name
        assert_text "In the call: #{@left.user.name}"
      end
      sleep 3.5
      assert_hears 1
      click_on "Friends"
      assert_current_path friendships_path
      assert_hears 1
      find(".call-bar .mute").click
      assert_selector ".call-bar .mute.-off"
    end
    on(@left) { assert_selector ".seat.-right[data-call=off]" }

    on(@you) do
      find(".call-bar .back").click
      assert_selector ".table-app.-in-call .mic-button.-off"
      assert_no_selector ".call-bar"
      assert_hears 1
      go_to_games
      within(".call-bar") { find(".leave").click }
      assert_no_selector ".call-bar"
    end
    on(@left) { assert_no_selector ".seat[data-call]" }
  end

  test "a call goes on at another table until the player joins the call there" do
    other = create_game(@you.user, "Other table")
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end

    on(@you) do
      go_to_games
      click_on other.name
      assert_selector ".voice-box"
      assert_selector ".call-bar", text: @game.name
      assert_hears 1
      click_on "Join"
      assert_no_selector ".call-bar"
      assert_selector ".game-page.-in-call"
      assert_text "Waiting for the others to join"
    end
    on(@left) { assert_no_selector ".seat[data-call]" }
  end

  test "signing out ends the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      assert_selector ".call-bar"
      execute_script <<~JS
        const form = document.createElement("form")
        form.method = "post"
        form.action = "/session"
        form.innerHTML = '<input name="_method" value="delete">'
        document.body.append(form)
        form.requestSubmit()
      JS
      assert_current_path new_session_path
      assert_not evaluate_async_script("import('call').then(({ state }) => arguments[0](state().inCall))")
    end
  end

  test "a new game can start with a call" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      fill_in "Name", with: "Family night"
      check "Start a voice call"
      click_on "Create Game"
      assert_selector ".game-page.-in-call"
      assert_text "Waiting for the others to join"
    end
    game = Game.find_by!(name: "Family night")
    game.players.create!(user: @left.user)

    on(@left) do
      @game = game
      open_game(@left)
      assert_text "In the call: #{@you.user.name}"
      click_on "Join"
      assert_hears 1
    end
    on(@you) { assert_hears 1 }
  end

  test "a new game starts without a call unless asked" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      fill_in "Name", with: "Quiet night"
      click_on "Create Game"
      assert_selector ".game-page .voice-box"
      assert_button "Join"
      assert_no_selector ".-in-call"
    end
  end

  test "joining on another device moves the call there" do
    using_session(:phone) do
      open_game(@you)
      join_call
    end
    using_session(:computer) do
      open_game(@you)
      join_call
      assert_button "Leave"
    end

    using_session(:phone) { assert_button "Join" }
  end

  test "a dropped connection to the server doesn't cut the voices" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end
    on(@you) { assert_hears 1 }

    on(@left) do
      evaluate_async_script <<~JS
        const done = arguments[0]
        import("@hotwired/turbo-rails").then(async ({ cable }) => { (await cable.getConsumer()).connection.reopen(); done() })
      JS
    end

    on(@you) do
      20.times do
        assert_selector ".seat.-left[data-call]", wait: 0
        sleep 0.1
      end
      assert_hears 1
    end
  end

  test "a player who loses their seat leaves the call" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end
    on(@you) { assert_hears 1 }

    @game.replace_player!(@left, Bot.free_for(@game))

    on(@you) do
      assert_hears 0
      assert_text "Waiting for the others to join"
    end
  end

  test "the microphone is let go when the call can't start" do
    on(@you) do
      open_game(@you)
      execute_script <<~JS
        const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
        navigator.mediaDevices.getUserMedia = (...args) => window.asking = ask(...args)
        const send = window.fetch
        window.fetch = (...args) => String(args[0]).endsWith("/call") ? Promise.reject(new TypeError("offline")) : send(...args)
      JS
      find(".chat-button").click
      click_on "Join"
      assert_text "The call didn't start"
      assert_equal "ended", evaluate_async_script("window.asking.then((stream) => setTimeout(arguments[0], 0, stream.getTracks()[0].readyState))")
    end
  end

  test "says what to do when the microphone is refused" do
    on(@you) do
      open_game(@you)
      execute_script "navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException('no', 'NotAllowedError'))"
      find(".chat-button").click
      click_on "Join"
      assert_text "Allow it in your browser's settings"
      assert_button "Join"
    end
  end

  private

  def go_to_games
    execute_script "import('@hotwired/turbo-rails').then(({ Turbo }) => Turbo.visit('#{games_path}'))"
    assert_selector "h1", text: "My Games"
  end

  def create_game(user, name)
    Game.with_usual_rules(user).tap do |game|
      game.name = name
      game.players.build(user:, owner: true, dealer: true)
      game.save!
    end
  end

  def on(player, &)
    using_session(player.id, &)
  end

  def join_call
    find(".chat-button").click
    click_on "Join"
    assert_button "Leave"
  end

  def assert_hears(count)
    deadline = 10.seconds.from_now
    heard = nil
    until (heard = evaluate_async_script(HEARS)) == count
      flunk "hears #{heard} players instead of #{count}" if Time.current > deadline
      sleep 0.1
    end
  end

  def open_game(player)
    visit new_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path new_session_path
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
  end
end
