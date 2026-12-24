require "application_system_test_case"

class PhotosTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    @user.update!(password: "password")
    @file = Tempfile.new([ "me", ".png" ], binmode: true)
    halves = ChunkyPNG::Image.new(800, 400, ChunkyPNG::Color.rgb(220, 0, 0))
    halves.rect(400, 0, 799, 399, ChunkyPNG::Color.rgb(0, 0, 220), ChunkyPNG::Color.rgb(0, 0, 220))
    @file.write(halves.to_blob)
    @file.flush
  end

  teardown { @file.close! }

  test "a player moves the photo into the circle and it is saved" do
    sign_in
    visit settings_path
    choose_photo
    within ".photo-dialog" do
      drag_picture_right
      find("input[type=range]").send_keys(:right)
      click_on "Use this photo"
    end

    assert_text "Your photo is saved."
    assert_selector ".photo-picker img.photo"
    red, _, blue = middle_of_saved_photo
    assert_operator red, :>, 180
    assert_operator blue, :<, 60

    click_on "Remove photo"
    assert_text "Your photo is removed."
    assert_no_selector ".photo-picker img.photo"
  end

  test "cancelling or picking a broken file changes nothing" do
    sign_in
    visit settings_path
    choose_photo
    click_on "Cancel"
    assert_no_selector ".photo-dialog"

    broken = Tempfile.new([ "broken", ".png" ])
    broken.write("not a picture")
    broken.flush
    attach_photo(broken.path)
    assert_text "We couldn't open that photo."
    assert_nil @user.reload.photo
  ensure
    broken&.close!
  end

  test "a photo that could not be sent does not look saved" do
    sign_in
    visit settings_path
    choose_photo
    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    click_on "Use this photo"

    assert_text "Your photo wasn't saved."
    assert_no_selector ".photo-picker img.photo"
  ensure
    page.driver.browser.delete_network_conditions
  end

  test "a phone offers the front camera, a computer does not" do
    sign_in
    visit settings_path
    assert_text "Choose a photo"
    assert_no_text "Take a picture"

    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "any-pointer", value: "coarse" } ])
    visit settings_path
    assert_text "Take a picture"
    find(".photo-picker .file[capture=user]", visible: :all).set(@file.path)
    click_on "Use this photo"
    assert_text "Your photo is saved."
  end

  private

  def sign_in
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
  end

  def middle_of_saved_photo
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      const image = document.querySelector(".photo-picker img.photo")
      image.decode().then(() => {
        const context = Object.assign(document.createElement("canvas"), { width: 100, height: 100 }).getContext("2d")
        context.drawImage(image, 0, 0, 100, 100)
        done(Array.from(context.getImageData(50, 50, 1, 1).data))
      })
    JS
  end

  def choose_photo
    attach_photo(@file.path)
    assert_selector ".photo-dialog[open]"
  end

  def attach_photo(path)
    find(".photo-picker .file:not([capture])", visible: :all).set(path)
  end

  def drag_picture_right
    stage = find(".frame").native
    page.driver.browser.action.move_to(stage).click_and_hold.move_by(120, 0).release.perform
  end
end
