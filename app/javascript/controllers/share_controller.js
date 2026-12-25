import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["link", "button"]
  static values = { url: String, title: String, text: String, copyLabel: String, copiedLabel: String }

  connect() {
    if (!this.canShare) this.buttonTarget.textContent = this.copyLabelValue
    this.label = this.buttonTarget.textContent
  }

  disconnect() {
    clearTimeout(this.resetTimer)
  }

  get shareData() {
    return { title: this.titleValue, text: `${this.textValue}\n${this.urlValue}` }
  }

  get canShare() {
    return typeof navigator.share === "function" && (!navigator.canShare || navigator.canShare(this.shareData))
  }

  select() {
    this.linkTarget.select()
  }

  async share() {
    if (this.canShare) {
      try {
        await navigator.share(this.shareData)
        return
      } catch (error) {
        window.problems?.happened?.("share ended", { error })
        if (error.name === "AbortError") return
      }
    }
    await this.copy()
  }

  async copy() {
    try {
      await navigator.clipboard.writeText(this.urlValue)
    } catch (error) {
      window.problems?.happened?.("copy failed", { error })
      this.select()
      return
    }
    this.buttonTarget.textContent = this.copiedLabelValue
    clearTimeout(this.resetTimer)
    this.resetTimer = setTimeout(() => { this.buttonTarget.textContent = this.label }, 2000)
  }
}
