import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["state"]
  static values = { publicKey: String, url: String }

  connect() {
    this.refresh()
  }

  get supported() {
    return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window
  }

  async refresh() {
    if (!this.supported) return this.show("unsupported")
    if (Notification.permission === "denied") return this.show("denied")

    const subscription = await this.currentSubscription()
    if (subscription && Notification.permission === "granted") {
      this.show((await this.save(subscription)) ? "on" : "failed")
    } else {
      this.show("off")
    }
  }

  async enable() {
    if (!this.supported) return this.show("unsupported")

    const permission = await Notification.requestPermission()
    window.problems?.happened?.(`notifications ${permission}`)
    if (permission !== "granted") return this.show(permission === "denied" ? "denied" : "off")

    try {
      const registration = await this.registration()
      const subscription = await registration.pushManager.getSubscription() ||
        await registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: this.applicationServerKey })

      this.show((await this.save(subscription)) ? "on" : "failed")
    } catch (error) {
      console.error(error)
      this.show("failed")
    }
  }

  async disable() {
    const subscription = await this.currentSubscription()
    if (subscription) {
      await this.request("DELETE", { endpoint: subscription.endpoint })
      await subscription.unsubscribe()
    }
    this.show("off")
  }

  async registration() {
    await navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
    return navigator.serviceWorker.ready
  }

  async currentSubscription() {
    const registration = await navigator.serviceWorker.getRegistration("/")
    return registration?.pushManager.getSubscription()
  }

  async save(subscription) {
    const { endpoint, keys } = subscription.toJSON()
    const response = await this.request("POST", { endpoint, p256dh_key: keys.p256dh, auth_key: keys.auth })
    return response.ok
  }

  request(method, pushSubscription) {
    return fetch(this.urlValue, {
      method,
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content
      },
      body: JSON.stringify({ push_subscription: pushSubscription })
    })
  }

  show(state) {
    this.stateTargets.forEach((element) => {
      element.hidden = element.dataset.state !== state
    })
  }

  get applicationServerKey() {
    const base64 = this.publicKeyValue.replace(/-/g, "+").replace(/_/g, "/")
    const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4)
    return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0))
  }
}
