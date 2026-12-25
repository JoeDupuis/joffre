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

    if (!this.briefValue) return

    this.countDown = this.countDown.bind(this)
    this.tableMayHaveOpened = this.tableMayHaveOpened.bind(this)
    document.addEventListener("visibilitychange", this.countDown)
    document.addEventListener("turbo:render", this.tableMayHaveOpened)
    this.countDown()
  }

  disconnect() {
    clearTimeout(this.timer)
    document.removeEventListener("visibilitychange", this.countDown)
    document.removeEventListener("turbo:render", this.tableMayHaveOpened)
  }

  tableMayHaveOpened() {
    if (!this.timer) this.countDown()
  }

  countDown() {
    clearTimeout(this.timer)
    this.timer = null
    if (document.hidden || !document.querySelector("body > .table-app")) return

    this.timer = setTimeout(() => this.fade(), TIME_TO_READ)
  }

  async fade() {
    await this.element.animate({ opacity: [1, 0] }, { duration: FADE, fill: "forwards" }).finished
    this.dismiss()
  }

  dismiss() {
    this.element.remove()
  }
}
