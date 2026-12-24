import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

const HEARTBEAT = 15000

export default class extends Controller {
  static values = { game: Number, waiting: Boolean }

  report = () => {
    if (this.waitingValue) this.subscription?.perform("waiting")
    if (document.visibilityState === "visible") this.subscription?.perform("here")
  }

  connect() {
    document.addEventListener("visibilitychange", this.report)
    this.timer = setInterval(this.report, HEARTBEAT)
  }

  gameValueChanged() {
    this.unsubscribe()
    const subscribing = cable.subscribeTo({ channel: "PresenceChannel", game_id: this.gameValue }, { connected: this.report })
    this.subscribing = subscribing
    subscribing.then((subscription) => {
      if (this.subscribing === subscribing) this.subscription = subscription
    })
  }

  unsubscribe() {
    this.subscribing?.then((subscription) => subscription.unsubscribe())
    this.subscribing = this.subscription = null
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.report)
    clearInterval(this.timer)
    this.unsubscribe()
  }
}
