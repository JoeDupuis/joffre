import { Controller } from "@hotwired/stimulus"

const YEAR = 365 * 24 * 60 * 60
const onIphoneOrIpad = /iPhone|iPad|iPod/.test(navigator.userAgent) || (/Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints > 1)

export default class extends Controller {
  connect() {
    this.show()
  }

  show() {
    this.element.hidden = !onIphoneOrIpad
  }

  dismiss() {
    document.cookie = `iphone_invited=1; path=/; max-age=${YEAR}; SameSite=Lax`
    this.element.remove()
  }
}
