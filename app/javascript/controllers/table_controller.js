import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["menu"]

  connect() {
    this.preserve = this.preserve.bind(this)
    document.addEventListener("turbo:before-morph-element", this.preserve)
  }

  disconnect() {
    document.removeEventListener("turbo:before-morph-element", this.preserve)
  }

  openNote({ currentTarget }) {
    const note = document.getElementById(currentTarget.getAttribute("aria-controls"))
    note?.showModal()
  }

  dismissNote({ currentTarget, target, clientX, clientY }) {
    if (target !== currentTarget) return
    const { left, top, right, bottom } = currentTarget.getBoundingClientRect()
    if (clientX < left || clientX > right || clientY < top || clientY > bottom) currentTarget.close()
  }

  openMenu() {
    if (!this.hasMenuTarget) return

    this.menuTarget.hidden = false
    this.menuTarget.querySelector("[data-action='table#closeMenu']")?.focus()
  }

  closeMenu() {
    if (this.hasMenuTarget) this.menuTarget.hidden = true
  }

  preserve(event) {
    const { newElement } = event.detail
    if (event.target.matches?.("dialog.table-note[open]") && newElement?.id === event.target.id) newElement.open = true
    if (!this.hasMenuTarget || event.target !== this.menuTarget) return
    if (newElement?.dataset.tableTarget !== "menu") return

    newElement.hidden = this.menuTarget.hidden
  }
}
