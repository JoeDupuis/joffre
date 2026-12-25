import { Controller } from "@hotwired/stimulus"
import { insideAndroidApp, insideIphoneApp } from "passkey_browser"

export default class extends Controller {
  static values = { phone: String }

  connect() {
    this.show()
  }

  show() {
    this.element.hidden = !(this.phoneValue === "iphone" ? insideIphoneApp : insideAndroidApp)
  }
}
