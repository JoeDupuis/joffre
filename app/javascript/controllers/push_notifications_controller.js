import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["state"]
  static values = { publicKey: String, url: String }

  connect() {
    this.appChanged = () => this.refresh()
    this.cameBack = () => { if (this.app && !document.hidden) this.refresh() }
    window.addEventListener("joffre:alerts", this.appChanged)
    document.addEventListener("visibilitychange", this.cameBack)
    this.refresh()
  }

  disconnect() {
    window.removeEventListener("joffre:alerts", this.appChanged)
    document.removeEventListener("visibilitychange", this.cameBack)
  }

  get supported() {
    return "serviceWorker" in navigator && "PushManager" in window && "Notification" in window
  }

  get app() {
    return window.joffreAlerts
  }

  async refresh() {
    if (this.app) return this.askApp("state")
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
    if (this.app) return this.askApp("enable")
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
    if (this.app) return this.disableInApp()

    const subscription = await this.currentSubscription()
    if (subscription) {
      await this.request("DELETE", { endpoint: subscription.endpoint })
      await subscription.unsubscribe()
    }
    this.show("off")
  }

  async askApp(action) {
    try {
      const { permission, subscription } = await this.app.ask(action, this.publicKeyValue)
      if (action === "enable") window.problems?.happened?.(`app notifications ${permission}`)

      if (permission !== "granted") {
        if (subscription) await this.request("DELETE", { endpoint: subscription.endpoint })
        this.show(permission === "denied" ? "denied" : "off")
      } else if (subscription) {
        this.show((await this.subscribe(subscription)) ? "on" : "failed")
      } else {
        this.show(action === "enable" ? "failed" : "off")
      }
    } catch (error) {
      console.error(error)
      this.show("failed")
    }
  }

  async disableInApp() {
    try {
      const { subscription } = await this.app.ask("state", this.publicKeyValue)
      const response = subscription && await this.request("DELETE", { endpoint: subscription.endpoint })
      if (response && !response.ok) return

      await this.app.ask("disable", this.publicKeyValue)
      this.show("off")
    } catch (error) {
      console.error(error)
    }
  }

  async registration() {
    await navigator.serviceWorker.register("/service-worker.js", { scope: "/" })
    return navigator.serviceWorker.ready
  }

  async currentSubscription() {
    const registration = await navigator.serviceWorker.getRegistration("/")
    return registration?.pushManager.getSubscription()
  }

  save(subscription) {
    const { endpoint, keys } = subscription.toJSON()
    return this.subscribe({ endpoint, p256dh_key: keys.p256dh, auth_key: keys.auth })
  }

  async subscribe(subscription) {
    const response = await this.request("POST", subscription)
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
