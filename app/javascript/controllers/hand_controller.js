import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["flag"]
  static values = { refusal: String }

  pick(event) {
    const slot = event.currentTarget
    if (event.detail === 0 || !this.touched(event) || slot.classList.contains("-lifted")) return

    event.preventDefault()
    this.lower()
    slot.classList.add("-lifted")
    if (this.hasFlagTarget) this.flagTarget.textContent = event.params.prompt
  }

  lower() {
    this.element.querySelectorAll(".-lifted").forEach((slot) => slot.classList.remove("-lifted"))
  }

  touched(event) {
    return event.pointerType ? event.pointerType !== "mouse" : window.matchMedia("(hover: none)").matches
  }

  refuse(event) {
    const slot = event.currentTarget
    this.lower()
    slot.classList.remove("-shake")
    void slot.offsetWidth
    slot.classList.add("-shake")
    slot.addEventListener("animationend", () => slot.classList.remove("-shake"), { once: true })

    if (this.hasFlagTarget && this.refusalValue) this.flagTarget.textContent = this.refusalValue
  }
}
