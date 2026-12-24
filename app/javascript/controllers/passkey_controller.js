import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

export default class extends Controller {
  static targets = ["button", "problem"]
  static values = { optionsUrl: String, url: String, canceled: String, failed: String, suggest: Boolean, already: String, unavailable: String }

  connect() {
    if (window.PublicKeyCredential && navigator.credentials) return this.suggest()

    this.buttonTarget.hidden = true
    if (this.unavailableValue) this.explain(this.unavailableValue)
  }

  disconnect() {
    this.suggestion?.abort()
  }

  async suggest() {
    if (!this.suggestValue || document.documentElement.hasAttribute("data-turbo-preview")) return

    this.suggestion?.abort()
    const { signal } = this.suggestion = new AbortController()

    try {
      if (!await PublicKeyCredential.isConditionalMediationAvailable?.() || signal.aborted) return
      const options = await this.post(this.optionsUrlValue, {}, signal)
      const credential = await this.ask(options, { mediation: "conditional", signal })
      const { location } = await this.post(this.urlValue, { credential })
      this.leave(location)
    } catch (error) {
      if (!signal.aborted && error instanceof Refusal && error.message) this.explain(error.message)
    }
  }

  async signIn() {
    this.suggestion?.abort()
    await this.run((options) => this.ask(options))
    if (this.element.isConnected && !this.buttonTarget.disabled) this.suggest()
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

    try {
      const credential = await ceremony(await this.post(this.optionsUrlValue))
      const { location } = await this.post(this.urlValue, { credential })
      this.leave(location)
    } catch (error) {
      if (error.location) return this.leave(error.location)
      this.buttonTarget.disabled = false
      this.explain(this.reason(error))
    }
  }

  leave(location) {
    Turbo.cache.clear()
    Turbo.visit(location, { action: "replace" })
  }

  reason(error) {
    if (error instanceof Refusal) return error.message || this.failedValue
    if (error.name === "InvalidStateError" && this.alreadyValue) return this.alreadyValue
    if (["NotAllowedError", "AbortError", "NotSupportedError", "ConstraintError"].includes(error.name)) return this.canceledValue
    console.error(error)
    return this.failedValue
  }

  explain(message) {
    this.problemTarget.textContent = message
    this.problemTarget.hidden = false
  }

  async post(url, body = {}, signal = undefined) {
    const response = await fetch(url, {
      method: "POST",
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
