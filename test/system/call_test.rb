require "application_system_test_case"

class CallTest < ApplicationSystemTestCase
  HEARS = "import('call').then(({ state }) => arguments[0](state().people.filter(({ connected }) => connected).length))"

  def self.expected_seconds(_test)
    8
  end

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
      click_on "Hang up"
      assert_no_selector ".mic-button"
    end

    on(@you) do
      assert_no_selector ".seat.-partner[data-call]"
      assert_hears 1
    end
  end

  test "a muted player is silent in the call, there and on other pages" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        execute_script VOICE if player == @left
        join_call
      end
    end

    on(@you) do
      assert_hears 1
      find(".chat .close").click
      assert_equal [ false ], silent_voices
      find(".seat.-left .about").click(x: 12, y: 20)
      click_on "Mute"
      assert_text "is muted"
      assert_hears 1
      assert_equal [ true ], silent_voices
      click_on "Unmute"
      assert_text "is no longer muted"
      assert_equal [ false ], silent_voices

      @you.user.silence!(@left.user)
      Timeout.timeout(5) { sleep 0.1 until silent_voices == [ true ] }
    end
  end

  test "a call goes on when the game starts" do
    @game.update_columns(status: Game.statuses[:pending])
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        click_on "Join"
        assert_button "Hang up"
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

  test "going back to the call's table cancels a move to another table" do
    other = create_game(@you.user, "Other table")
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      hold_requests
      click_on "Join"
      find(".call-bar .back").click
      assert_selector ".table-app.-in-call"
      execute_script "window.answer()"
      sleep 0.5
      assert_selector ".table-app.-in-call"
      assert_no_selector ".call-bar"
    end
  end

  test "hanging up cancels a move to another table without an error" do
    other = create_game(@you.user, "Other table")
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      hold_requests
      click_on "Join"
      find(".call-bar .leave").click
      execute_script "window.answer()"
      sleep 0.5
      assert_no_text "The call didn't start"
      assert_button "Join"
      assert_not in_call?
    end
  end

  test "a muted player stays muted at another table" do
    other = create_game(@you.user, "Other table")
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      find(".call-bar .mute").click
      click_on "Join"
      assert_selector ".game-page.-in-call .voice-box .mute.-off"
    end
  end

  test "a call with only bots can be hung up at the table" do
    @players.without(@you).each { |player| @game.replace_player!(player, Bot.free_for(@game)) }
    on(@you) do
      open_game(@you)
      assert_no_selector ".chat-button"
      execute_script "import('call').then(({ join }) => join())"
      find(".chat-button").click
      click_on "Hang up"
      assert_no_selector ".table-app.-in-call"
    end
  end

  test "opening a game from an alert keeps the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      execute_script <<~JS
        const { port1, port2 } = new MessageChannel()
        port1.onmessage = ({ data }) => window.told = data
        navigator.serviceWorker.dispatchEvent(new MessageEvent("message", { data: { visit: "#{game_path(games(:bidding_game))}" }, ports: [ port2 ] }))
      JS
      assert_current_path game_path(games(:bidding_game))
      assert_selector ".call-bar"
      assert_equal "visiting", evaluate_script("window.told")
    end
  end

  test "signing out ends the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      assert_selector ".call-bar"
      sign_out
      assert_not in_call?
    end
  end

  test "a new game can start with a call" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      start_game_with_call "Family night"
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

  test "a player in a call still sees who is in another table's call" do
    other = create_game(@you.user, "Other table")
    other.players.create!(user: @left.user)
    on(@left) do
      open_game(@left, other)
      click_on "Join"
      assert_selector ".-in-call"
    end

    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      assert_selector ".call-bar"
      assert_selector ".game-lobby .voice-box", text: "In the call: #{@left.user.name}"
    end
  end

  test "a call that can't move to another table stays where it is" do
    other = create_game(@you.user, "Other table")
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }

    on(@you) do
      visit_softly game_path(other)
      assert_selector ".call-bar"
      execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
      click_on "Join"
      assert_text "The call didn't start"
      assert_selector ".call-bar"
      assert_hears 1
    end
  end

  test "signing out while the microphone is being asked for keeps it off" do
    on(@you) do
      open_game(@you)
      hold_microphone
      find(".chat-button").click
      click_on "Join"
      sign_out
      release_microphone
      assert_equal "ended", evaluate_async_script("window.asking.then((stream) => setTimeout(arguments[0], 300, stream.getTracks()[0].readyState))")
      assert_not in_call?
    end
  end

  test "a new game's call replaces one still waiting for the microphone" do
    on(@you) do
      open_game(@you)
      hold_microphone
      find(".chat-button").click
      click_on "Join"
      visit_softly new_game_path
      start_game_with_call "Family night"
      release_microphone
      assert_selector ".game-page.-in-call"
      assert_no_selector ".call-bar"
    end
  end

  test "asking for a call after the session ended doesn't start one in another game" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      @you.user.sessions.destroy_all
      start_game_with_call "Family night"
      assert_current_path new_session_path
      visit_softly password_session_path
      fill_in "email_address", with: @you.user.email_address
      fill_in "password", with: "password"
      click_on "Sign in"
      assert_no_current_path password_session_path
      visit_softly game_path(@game)
      assert_selector ".table-app"
      sleep 0.5
      assert_not in_call?
    end
  end

  test "a player who lost their seat while offline leaves the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      assert_selector ".call-bar"
      evaluate_async_script("import('@hotwired/turbo-rails').then(async ({ cable }) => { (await cable.getConsumer()).disconnect(); arguments[0]() })")
      @game.players.find(@you.id).destroy!
      execute_script("import('@hotwired/turbo-rails').then(async ({ cable }) => (await cable.getConsumer()).connect())")
      assert_no_selector ".call-bar"
      assert_not in_call?
    end
  end

  test "says so when the microphone stops away from the table" do
    on(@you) do
      open_game(@you)
      execute_script <<~JS
        const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
        navigator.mediaDevices.getUserMedia = (...args) => window.asking = ask(...args)
      JS
      join_call
      go_to_games
      execute_script <<~JS
        navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException("no", "NotReadableError"))
        window.asking.then((stream) => stream.getTracks().forEach((track) => { track.stop(); track.dispatchEvent(new Event("ended")) }))
      JS
      assert_selector ".call-bar.-problem", text: "your microphone stopped"
      find(".call-bar .close").click
      assert_no_selector ".call-bar"
    end
  end

  test "the chat can be closed at another table during a call" do
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(games(:bidding_game))
      assert_selector ".call-bar"
      [ [ 1400, 1400 ], [ 800, 560 ], [ 500, 900 ] ].each do |size|
        current_window.resize_to(*size)
        find(".chat-button").click if page.has_selector?(".chat[hidden]", visible: :all, wait: 0.5)
        find(".chat .close").click
        assert_no_selector ".chat"
        assert_selector ".call-bar"
      end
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
      assert_button "Hang up"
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

  test "an iPhone switches its sound to recording before asking for the microphone" do
    on(@you) do
      open_game(@you)
      act_like_an_iphone
      join_call
      assert_equal "play-and-record", evaluate_script("navigator.audioSession.type")
      click_on "Hang up"
      assert_button "Join"
      assert_equal "ambient", evaluate_script("navigator.audioSession.type")
    end
  end

  test "an iPhone goes back to its usual sound when the call can't start" do
    on(@you) do
      open_game(@you)
      act_like_an_iphone
      execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
      find(".chat-button").click
      click_on "Join"
      assert_text "The call didn't start"
      assert_equal "ambient", evaluate_script("navigator.audioSession.type")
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

  def silent_voices
    evaluate_async_script "import('call').then(({ state }) => arguments[0](state().people.map(({ silenced }) => silenced)))"
  end

  def go_to_games
    visit_softly games_path
    assert_selector "h1", text: "My Games"
  end

  def visit_softly(path)
    execute_script "import('@hotwired/turbo-rails').then(({ Turbo }) => Turbo.visit('#{path}'))"
    assert_current_path path
  end

  def start_game_with_call(name)
    fill_in "Name", with: name
    check "Start a voice call"
    click_on "Create Game"
  end

  def sign_out
    execute_script <<~JS
      const form = document.createElement("form")
      form.method = "post"
      form.action = "/session"
      form.innerHTML = '<input name="_method" value="delete">'
      document.body.append(form)
      form.requestSubmit()
    JS
    assert_current_path new_session_path
    assert_field "email_address"
  end

  def in_call?
    evaluate_async_script("import('call').then(({ state }) => arguments[0](state().inCall))")
  end

  def act_like_an_iphone
    execute_script <<~JS
      const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
      Object.defineProperty(navigator, "audioSession", { value: { type: "ambient" }, configurable: true })
      navigator.mediaDevices.getUserMedia = (...args) => {
        if ([ "auto", "play-and-record" ].includes(navigator.audioSession.type)) return ask(...args)

        return Promise.reject(new DOMException("AudioSession category is not compatible with audio capture.", "InvalidStateError"))
      }
    JS
  end

  def hold_microphone
    execute_script <<~JS
      const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
      const allowed = new Promise((resolve) => window.allow = resolve)
      navigator.mediaDevices.getUserMedia = (...args) => window.asking = allowed.then(() => ask(...args))
    JS
  end

  def hold_requests
    execute_script <<~JS
      const send = window.fetch
      const allowed = new Promise((resolve) => window.answer = resolve)
      window.fetch = (...args) => String(args[0]).endsWith("/call") ? allowed.then(() => send(...args)) : send(...args)
    JS
  end

  def release_microphone
    execute_script "window.allow()"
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
    assert_button "Hang up"
  end

  def assert_hears(count)
    deadline = 10.seconds.from_now
    heard = nil
    until (heard = evaluate_async_script(HEARS)) == count
      flunk "hears #{heard} players instead of #{count}" if Time.current > deadline
      sleep 0.1
    end
  end

  def open_game(player, game = @game)
    visit password_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
    visit game_path(game)
    assert_selector "#game-stream[connected]", visible: :all
  end
end
