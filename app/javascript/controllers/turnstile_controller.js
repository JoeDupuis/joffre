import { Controller } from "@hotwired/stimulus"
import { cardsLeftAlone, formUsed } from "hero/intro"

const SCRIPT = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit"
const FULL_WIDTH = 300
const LONGEST_WAIT = 20000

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
  static targets = ["widget", "waiting", "confirm", "failed"]
  static values = { siteKey: String, field: String, language: String }

  async connect() {
    this.life = new AbortController()
    const { signal } = this.life
    this.form = this.element.closest("form")
    this.form.addEventListener("submit", this.hold, { capture: true })
    this.form.addEventListener("turbo:submit-end", this.sent)
    this.reset()
    await Promise.race([formUsed(this.form, signal), cardsLeftAlone(signal)])
    if (!signal.aborted && !this.attempt) this.start()
  }

  disconnect() {
    this.life.abort()
    this.form.removeEventListener("submit", this.hold, { capture: true })
    this.form.removeEventListener("turbo:submit-end", this.sent)
    this.reset()
  }

  hold = (event) => {
    if (this.token) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.submitter = event.submitter
    this.held = true
    if (this.broken || !this.attempt) this.start()
    this.refresh()
    if (!this.interactive) this.waitingTarget.focus({ preventScroll: true })
  }

  sent = ({ detail: { error } }) => {
    if (!error) return

    this.start()
    this.release()
  }

  async start() {
    this.clearWidget()
    this.broken = false
    this.interactive = false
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
        "before-interactive-callback": () => this.interact(true),
        "after-interactive-callback": () => this.interact(false),
        "refresh-expired": "never",
        "expired-callback": () => this.expired(),
        "error-callback": (code) => {
          this.fail(code)
          return true
        }
      })
    } catch (error) {
      if (attempt === this.attempt) this.fail(error)
    }
  }

  interact(interactive) {
    this.interactive = interactive
    if (interactive) this.broken = false
    this.refresh()
  }

  passed(token) {
    this.token = token
    this.broken = false
    this.interactive = false
    const held = this.held
    this.held = false
    this.sending = held
    this.refresh()
    if (held) this.form.requestSubmit(this.submitter)
  }

  async expired() {
    this.token = null
    this.attempt = null
    const { signal } = this.life
    await formUsed(this.form, signal)
    if (!signal.aborted && !this.attempt) this.start()
  }

  fail(reason) {
    window.problems?.report("Human check failed", { message: String(reason) })
    this.token = null
    this.broken = true
    this.interactive = false
    this.release()
  }

  release() {
    const wasHidden = this.held || this.sending
    this.held = false
    this.sending = false
    this.refresh()
    if (wasHidden) this.submitter?.focus()
  }

  reset() {
    this.attempt = null
    this.held = false
    this.sending = false
    this.broken = false
    this.interactive = false
    this.refresh()
    this.clearWidget()
  }

  clearWidget() {
    this.token = null
    if (this.widget) window.turnstile?.remove(this.widget)
    this.widget = null
    this.widgetTarget.replaceChildren()
  }

  refresh() {
    const checking = this.held || this.sending
    this.form.classList.toggle("-checking", checking)
    this.waitingTarget.hidden = !checking || this.interactive
    this.confirmTarget.hidden = !this.interactive
    this.failedTarget.hidden = !this.broken

    clearTimeout(this.timer)
    if (this.held && !this.interactive) this.timer = setTimeout(() => this.fail("No answer"), LONGEST_WAIT)
  }
}
