import { Controller } from "@hotwired/stimulus"

const TIME_TO_READ = 4000
const FADE = 300

export default class extends Controller {
  static values = { closeBtnClass: String, brief: Boolean }

  connect() {
    const closeBtn = document.createElement("button")
    closeBtn.textContent = "×"
    closeBtn.classList.add(this.closeBtnClassValue || "closeBtn")
    closeBtn.addEventListener("click", () => this.dismiss())
    this.element.appendChild(closeBtn)

    if (this.briefValue && document.querySelector("body > .table-app")) this.leaveOnceRead()
  }

  disconnect() {
    clearTimeout(this.timer)
    document.removeEventListener("visibilitychange", this.countDown)
  }

  leaveOnceRead() {
    this.countDown = () => {
      clearTimeout(this.timer)
      if (!document.hidden) this.timer = setTimeout(() => this.fade(), TIME_TO_READ)
    }
    document.addEventListener("visibilitychange", this.countDown)
    this.countDown()
  }

  async fade() {
    await this.element.animate({ opacity: [1, 0] }, { duration: FADE, fill: "forwards" }).finished
    this.dismiss()
  }

  dismiss() {
    this.element.remove()
  }
}
