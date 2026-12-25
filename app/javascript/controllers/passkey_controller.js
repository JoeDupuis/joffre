import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { canUsePasskeys } from "passkey_browser"

const TOO_FAST_TO_BE_A_PERSON = 700
const LONGEST_WAIT = 500

export default class extends Controller {
  static targets = ["button", "problem", "email"]
  static values = { optionsUrl: String, url: String, canceled: String, failed: String, suggest: Boolean, already: String, unavailable: String, optional: Boolean, known: Array }

  async connect() {
    const usable = await canUsePasskeys()
    if (!this.element.isConnected) return
    this.buttonTargets.forEach((button) => { button.hidden = !usable })
    if (usable) return this.suggest()

    window.problems?.happened?.("passkey unavailable")
    if (!this.optionalValue) this.explain(this.unavailableValue)
  }

  disconnect() {
    this.suggestion?.abort()
  }

  suggest() {
    if (!this.suggestValue || document.documentElement.hasAttribute("data-turbo-preview")) return

    this.suggesting = this.waitForSuggestion()
  }

  async waitForSuggestion() {
    this.suggestion?.abort()
    const { signal } = this.suggestion = new AbortController()

    try {
      if (!await PublicKeyCredential.isConditionalMediationAvailable?.() || signal.aborted) return
      this.readyOptions = await this.post(this.optionsUrlValue, {}, { signal })
      const credential = await this.ask({ ...this.readyOptions, hints: [ "client-device" ] }, { mediation: "conditional", signal })
      window.problems?.happened?.("passkey picked from suggestions")
      this.readyOptions = null
      const { location } = await this.post(this.urlValue, { credential })
      this.leave(location)
    } catch (error) {
      if (!signal.aborted) window.problems?.happened?.("passkey suggestion ended", { error })
      if (!signal.aborted && error instanceof Refusal && error.message) this.explain(error.message)
    }
  }

  async signIn() {
    this.suggestion?.abort()
    await Promise.race([ this.suggesting, new Promise((resolve) => setTimeout(resolve, LONGEST_WAIT)) ])
    const allowCredentials = this.knownValue.map((id) => ({ id: decode(id), type: "public-key", transports: [ "internal" ] }))
    const signedIn = await this.run((options) => this.ask({ ...options, allowCredentials }))
    if (!signedIn) this.post(this.urlValue, {}, { method: "DELETE" }).catch(() => {})
  }

  signInFromElsewhere() {
    return this.run((options) => this.ask({ ...options, hints: [ "hybrid" ] }))
  }

  async ask(options, request = {}) {
    const credential = await navigator.credentials.get({ ...request, publicKey: { ...options, challenge: decode(options.challenge) } })
    return {
      ...describe(credential),
      response: encodeAll(credential.response, ["clientDataJSON", "authenticatorData", "signature", "userHandle"])
    }
  }

  create() {
    return this.run(async (options) => {
      const credential = await navigator.credentials.create({
        publicKey: {
          ...options,
          challenge: decode(options.challenge),
          user: { ...options.user, id: decode(options.user.id) },
          excludeCredentials: (options.excludeCredentials || []).map((excluded) => ({ ...excluded, id: decode(excluded.id) }))
        }
      })
      return {
        ...describe(credential),
        response: encodeAll(credential.response, ["clientDataJSON", "attestationObject"])
      }
    })
  }

  async run(ceremony) {
    if (this.buttonTarget.disabled) return

    this.buttonTarget.disabled = true
    this.problemTarget.hidden = true
    let askedAt

    try {
      const options = this.readyOptions || await this.post(this.optionsUrlValue)
      this.readyOptions = null
      askedAt = Date.now()
      window.problems?.happened?.("passkey asked")
      const credential = await ceremony(options)
      window.problems?.happened?.("passkey given", { ms: Date.now() - askedAt })
      const { location } = await this.post(this.urlValue, { credential })
      this.leave(location)
      return true
    } catch (error) {
      if (error.location) return this.leave(error.location)
      this.buttonTarget.disabled = false
      window.problems?.happened?.("passkey not used", { error, ms: askedAt && Date.now() - askedAt })
      this.report(error, Date.now() - askedAt)
      this.explain(this.reason(error))
    }
  }

  leave(location) {
    Turbo.cache.clear()
    Turbo.visit(location, { action: "replace" })
  }

  report(error, waited) {
    const canceled = error.name === "NotAllowedError" && waited > TOO_FAST_TO_BE_A_PERSON
    if (canceled || [ "AbortError", "InvalidStateError", "TypeError" ].includes(error.name)) return

    const problem = error instanceof Refusal ? "Refused by Joffre" : `${error.name}: ${error.message}`
    window.problems?.report("Passkey failed", { message: problem })
  }

  reason(error) {
    if (error instanceof Refusal) return error.message || this.failedValue
    if (error.name === "InvalidStateError" && this.alreadyValue) return this.alreadyValue
    if (["NotAllowedError", "AbortError", "NotSupportedError", "ConstraintError"].includes(error.name)) return this.canceledValue
    if (error.name === "TypeError") console.error(error)
    return this.failedValue
  }

  explain(message) {
    this.problemTarget.textContent = message
    this.problemTarget.hidden = false
    if (this.hasEmailTarget) this.goToEmail()
  }

  goToEmail() {
    this.emailTarget.closest("details")?.setAttribute("open", "")
    this.emailTarget.focus()
  }

  async post(url, body = {}, { method = "POST", signal } = {}) {
    const response = await fetch(url, {
      method,
      signal,
      headers: {
        "Accept": "application/json",
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content
      },
      body: JSON.stringify(body)
    })
    const answer = await response.json().catch(() => ({}))
    if (!response.ok) throw new Refusal(answer)
    return answer
  }
}

class Refusal extends Error {
  constructor({ error, location }) {
    super(error)
    this.location = location
  }
}

function describe({ id, rawId, type, authenticatorAttachment }) {
  return { id, rawId: encode(rawId), type, authenticatorAttachment, clientExtensionResults: {} }
}

function encodeAll(response, names) {
  return Object.fromEntries(names.map((name) => [name, response[name] ? encode(response[name]) : null]))
}

function encode(buffer) {
  const binary = Array.from(new Uint8Array(buffer), (byte) => String.fromCharCode(byte)).join("")
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}

function decode(text) {
  const base64 = text.replace(/-/g, "+").replace(/_/g, "/")
  return Uint8Array.from(atob(base64), (character) => character.charCodeAt(0))
}
