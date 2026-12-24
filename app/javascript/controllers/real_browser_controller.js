import { Controller } from "@hotwired/stimulus"
import { insideAndroidApp } from "passkey_browser"

export default class extends Controller {
  connect() {
    this.element.hidden = !insideAndroidApp
  }
}
