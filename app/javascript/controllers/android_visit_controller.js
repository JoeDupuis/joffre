import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String }

  async connect() {
    if (!window.joffreApp) return

    try {
      await fetch(this.urlValue, { method: "POST", headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" } })
    } catch (error) {
      window.problems?.caught(error)
    }
  }
}
