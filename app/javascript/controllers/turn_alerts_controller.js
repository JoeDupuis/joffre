import { Controller } from "@hotwired/stimulus"
import { askWhilePlaying, startOn } from "turn_alerts"

export default class extends Controller {
  connect() {
    if (document.documentElement.hasAttribute("data-turbo-preview")) return

    startOn().catch((error) => console.error(error))
  }

  cameBack() {
    if (!document.hidden) this.connect()
  }

  playing({ target }) {
    if (target.matches("[data-starts-playing]")) askWhilePlaying()
  }
}
