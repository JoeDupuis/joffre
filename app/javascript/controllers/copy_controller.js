import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["text", "status"]
  static values = { label: String, copiedLabel: String }

  connect() {
    this.reset()
  }

  disconnect() {
    this.reset()
  }

  async copy() {
    try {
      await navigator.clipboard.writeText(this.textTarget.textContent.trim())
    } catch (error) {
      window.problems?.happened?.("copy failed", { error })
      window.getSelection().selectAllChildren(this.textTarget)
      return
    }
    this.statusTarget.textContent = this.copiedLabelValue
    clearTimeout(this.resetTimer)
    this.resetTimer = setTimeout(() => this.reset(), 2000)
  }

  reset() {
    clearTimeout(this.resetTimer)
    if (this.hasStatusTarget) this.statusTarget.textContent = this.labelValue
  }
}
