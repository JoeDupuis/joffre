import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  connect() {
    this.dropped = false
    this.refresh = this.refresh.bind(this)
    this.visibilityChanged = this.visibilityChanged.bind(this)
    this.pageShown = this.pageShown.bind(this)

    this.observer = new MutationObserver(() => this.connectionChanged())
    this.observer.observe(this.element, { attributes: true, attributeFilter: ["connected"] })
    document.addEventListener("visibilitychange", this.visibilityChanged)
    window.addEventListener("pageshow", this.pageShown)
    window.addEventListener("online", this.refresh)
  }

  disconnect() {
    this.observer.disconnect()
    document.removeEventListener("visibilitychange", this.visibilityChanged)
    window.removeEventListener("pageshow", this.pageShown)
    window.removeEventListener("online", this.refresh)
    clearTimeout(this.timer)
  }

  connectionChanged() {
    if (!this.element.hasAttribute("connected")) {
      this.dropped = true
    } else if (this.dropped) {
      this.dropped = false
      this.refresh()
    }
  }

  visibilityChanged() {
    if (document.visibilityState === "visible") this.refresh()
  }

  pageShown(event) {
    if (event.persisted) this.refresh()
  }

  refresh() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      if (document.visibilityState !== "visible") return

      Turbo.session.refresh(document.baseURI)
    }, 250)
  }
}
