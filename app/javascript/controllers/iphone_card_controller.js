import { Controller } from "@hotwired/stimulus"

const onIphoneOrIpad = /iPhone|iPad|iPod/.test(navigator.userAgent) || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1)

export default class extends Controller {
  connect() {
    this.show()
  }

  show() {
    this.element.hidden = !onIphoneOrIpad
  }
}
