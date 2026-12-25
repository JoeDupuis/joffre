import { Controller } from "@hotwired/stimulus"
import { emailWanted } from "passkey_browser"

export default class extends Controller {
  connect() {
    this.element.value = emailWanted
  }
}
