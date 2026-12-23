import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

const HEARTBEAT = 15000

export default class extends Controller {
  static values = { game: Number }

  report = () => this.subscription?.perform(document.visibilityState === "visible" ? "here" : "away")
  leave = () => this.subscription?.perform("away")

  connect() {
    document.addEventListener("visibilitychange", this.report)
    window.addEventListener("pagehide", this.leave)
    this.timer = setInterval(this.report, HEARTBEAT)
    this.subscribing = cable.subscribeTo({ channel: "PresenceChannel", game_id: this.gameValue }, { connected: this.report })
    this.subscribing.then((subscription) => { this.subscription = subscription })
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.report)
    window.removeEventListener("pagehide", this.leave)
    clearInterval(this.timer)
    this.subscribing.then((subscription) => subscription.unsubscribe())
  }
}
