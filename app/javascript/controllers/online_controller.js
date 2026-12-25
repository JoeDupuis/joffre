import { Controller } from "@hotwired/stimulus"
import { cable } from "@hotwired/turbo-rails"

const HEARTBEAT = 30000

export default class extends Controller {
  report = () => {
    if (document.visibilityState !== "visible") return

    this.subscription?.perform("here")
    if (this.labels.length) this.subscription?.perform("friends")
  }

  connect() {
    document.addEventListener("visibilitychange", this.report)
    this.timer = setInterval(this.report, HEARTBEAT)
    this.subscribing = cable.subscribeTo({ channel: "OnlineChannel" }, { connected: this.report, received: this.show })
    this.subscribing.then((subscription) => { this.subscription = subscription })
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.report)
    clearInterval(this.timer)
    this.subscribing.then((subscription) => subscription.unsubscribe())
  }

  show = ({ online }) => {
    this.labels.forEach((label) => { label.hidden = !online.includes(Number(label.dataset.onlineFriend)) })
  }

  get labels() {
    return document.querySelectorAll("[data-online-friend]")
  }
}
