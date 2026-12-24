import { Controller } from "@hotwired/stimulus"
import { linksOpenHere } from "passkey_browser"

export default class extends Controller {
  connect() {
    this.element.value = linksOpenHere ? "1" : ""
  }
}
