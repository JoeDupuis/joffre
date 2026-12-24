import { Controller } from "@hotwired/stimulus"

const SCRIPT = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit"
const FULL_WIDTH = 300

let loading = null

function loadTurnstile() {
  if (window.turnstile) return Promise.resolve(window.turnstile)

  loading ||= new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = SCRIPT
    script.async = true
    script.onload = () => window.turnstile ? resolve(window.turnstile) : reject(new Error("Turnstile did not start"))
    script.onerror = () => {
      script.remove()
      reject(new Error("Turnstile did not load"))
    }
    document.head.append(script)
  }).catch((error) => {
    loading = null
    throw error
  })

  return loading
}

export default class extends Controller {
  static targets = ["widget", "waiting", "failed"]
  static values = { siteKey: String, field: String, language: String }

  connect() {
    this.form = this.element.closest("form")
    this.form.addEventListener("submit", this.hold, { capture: true })
    this.reset()
    this.start()
  }

  disconnect() {
    this.form.removeEventListener("submit", this.hold, { capture: true })
    this.reset()
  }

  hold = (event) => {
    if (this.token) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.submitter = event.submitter
    this.held = true
    this.show("waiting")
    if (this.broken) this.start()
  }

  async start() {
    this.clearWidget()
    this.broken = false
    const attempt = this.attempt = Symbol()

    try {
      const turnstile = await loadTurnstile()
      if (attempt !== this.attempt) return

      this.widget = turnstile.render(this.widgetTarget, {
        sitekey: this.siteKeyValue,
        language: this.languageValue,
        size: this.element.clientWidth < FULL_WIDTH ? "compact" : "flexible",
        theme: "light",
        appearance: "interaction-only",
        "response-field-name": this.fieldValue,
        callback: (token) => this.passed(token),
        "expired-callback": () => { this.token = null },
        "error-callback": (code) => {
          this.fail(code)
          return true
        }
      })
    } catch (error) {
      if (attempt === this.attempt) this.fail(error)
    }
  }

  passed(token) {
    this.token = token
    this.broken = false
    this.show(null)
    if (!this.held) return

    this.held = false
    this.form.requestSubmit(this.submitter)
  }

  fail(reason) {
    window.problems?.report("Human check failed", { message: String(reason) })
    this.token = null
    this.broken = true
    this.held = false
    this.show("failed")
  }

  reset() {
    this.attempt = null
    this.held = false
    this.broken = false
    this.show(null)
    this.clearWidget()
  }

  clearWidget() {
    this.token = null
    if (this.widget) window.turnstile?.remove(this.widget)
    this.widget = null
    this.widgetTarget.replaceChildren()
  }

  show(message) {
    this.waitingTarget.hidden = message !== "waiting"
    this.failedTarget.hidden = message !== "failed"
  }
}
