import { Controller } from "@hotwired/stimulus"
import { suggestedAddress } from "email_typo"

export default class extends Controller {
  static targets = ["email", "question", "suggestion", "fix"]

  connect() {
    document.addEventListener("submit", this.check, { capture: true })
  }

  disconnect() {
    document.removeEventListener("submit", this.check, { capture: true })
    this.hide()
  }

  check = (event) => {
    if (event.target !== this.element) return

    const address = this.emailTarget.value
    const suggestion = address === this.kept ? null : suggestedAddress(address)
    if (!suggestion) return this.hide()

    event.preventDefault()
    event.stopImmediatePropagation()
    this.submitter = event.submitter
    this.suggestionTarget.textContent = suggestion
    this.questionTarget.hidden = false
    this.fixTarget.focus()
  }

  fix() {
    this.emailTarget.value = this.suggestionTarget.textContent
    this.send()
  }

  keep() {
    this.kept = this.emailTarget.value
    this.send()
  }

  hide() {
    this.questionTarget.hidden = true
  }

  send() {
    this.hide()
    this.element.requestSubmit(this.submitter)
  }
}
