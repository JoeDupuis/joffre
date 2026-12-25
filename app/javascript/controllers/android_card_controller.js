import { Controller } from "@hotwired/stimulus"
import { insideAndroidApp } from "passkey_browser"

const YEAR = 365 * 24 * 60 * 60

export default class extends Controller {
  static values = { once: Boolean }

  connect() {
    this.show()
  }

  show() {
    if (window.joffreApp || insideAndroidApp) return

    this.element.hidden = false
    this.remember()
  }

  remember() {
    if (!this.onceValue || this.element.hidden || document.visibilityState !== "visible") return

    document.cookie = `android_invited=1; path=/; max-age=${YEAR}; SameSite=Lax`
  }

  leave({ detail: { newBody } }) {
    if (!this.onceValue) return

    const wanted = newBody.querySelector("[data-controller='android-visit']")
    if (!wanted || newBody.querySelector(".android-card:not(#android_invitation)")) this.element.remove()
  }

  dismiss() {
    this.element.remove()
  }
}
